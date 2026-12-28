# Copyright (C) MMVIII - MMXXVI Execute Software.  All rights reserved.
# SPDX-License-Identifier: MIT
module cleanup_tests

import nil.std.core
import nil.std.io
import nil.std.system
import nil.std.text
import vessels.cleanup
import vessels.cleanup_host

fn row(id: i64) -> cleanup_object
  return cleanup_object { store: 3, view: 42, object_id: id, version: 6, generation: 7,
    owner: 0, kind: cleanup_cache, bytes: 200, retired: true, protected: false, pins: 0,
    roots: 0, exclusive: true }
end fn

fn policy()
  let rights = cleanup_request { profile: 8, system_right: true,
    trash_right: true, include_trash: false, scheduled: false }
  let item = row(1)
  let rows = [item]
  let plan = exec_anomalous_vessel_cleanup_preview(rows, rights).unwrap()
  if plan.bytes != 200 or not exec_anomalous_vessel_cleanup_revalidate(plan, rows, rights) then panic("preview") end if
  item.generation = 8
  if exec_anomalous_vessel_cleanup_revalidate(plan, rows, rights) then panic("changed generation") end if
  item.generation = 7
  item.view = 43
  if exec_anomalous_vessel_cleanup_revalidate(plan, rows, rights) then panic("changed view") end if
  item.view = 42
  item.version = 7
  if exec_anomalous_vessel_cleanup_revalidate(plan, rows, rights) then panic("changed version") end if
  item.version = 6
  rights.system_right = false
  if exec_anomalous_vessel_cleanup_revalidate(plan, rows, rights) then panic("revoked") end if
  rights.system_right = true
  let blocked: array<cleanup_object> = []
  for i in [1,2,3,4,5,6,7,8,9,10]
    blocked.push(row(i as i64))
  end for
  blocked[0].pins = 1
  blocked[1].roots = 1
  blocked[2].retired = false
  blocked[3].protected = true
  blocked[4].exclusive = false
  blocked[5].kind = 0
  blocked[6].owner = 8
  blocked[7].bytes = -1
  blocked[8].pins = -1
  blocked[9].generation = 0
  if exec_anomalous_vessel_cleanup_preview(blocked, rights).unwrap().bytes != 0 then panic("fail closed") end if
  let trash = row(2)
  trash.kind = cleanup_trash
  trash.owner = 8
  if exec_anomalous_vessel_cleanup_eligible(trash, rights) then panic("trash defaults") end if
  rights.include_trash = true
  if not exec_anomalous_vessel_cleanup_eligible(trash, rights) then panic("trash consent") end if
  rights.trash_right = false
  if exec_anomalous_vessel_cleanup_eligible(trash, rights) then panic("trash right") end if
  rights.trash_right = true
  rights.profile = 9
  if exec_anomalous_vessel_cleanup_eligible(trash, rights) then panic("other owner") end if
  rights.profile = 8
  rights.scheduled = true
  if exec_anomalous_vessel_cleanup_eligible(trash, rights) then panic("unattended trash") end if
  rows.push(row(1))
  if exec_anomalous_vessel_cleanup_preview(rows, rights).is_ok() then panic("alias") end if
  rows[1].object_id = 2
  rows[1].bytes = 9223372036854775807
  if exec_anomalous_vessel_cleanup_preview(rows, rights).is_ok() then panic("overflow") end if
  while rows.len() <= cleanup_limit
    rows.push(row(rows.len() + 1))
  end while
  if exec_anomalous_vessel_cleanup_preview(rows, rights).unwrap_error() != "inventory_limit" then panic("budget") end if
end fn

fn deposit(panel: cleanup_panel, kind: i64, bytes: array<u8>)
  if not exec_anomalous_vessel_cleanup_deposit(panel, kind, bytes) then panic(panel.message) end if
end fn

fn seed(panel: cleanup_panel)
  policy()
  if panel.cadence != 0 or panel.include_trash or panel.ready then panic("initial state") end if
  let payload: array<u8> = []
  while payload.len() < 16384
    payload.push((payload.len() mod 256) as u8)
  end while
  deposit(panel, cleanup_cache, payload)
  deposit(panel, cleanup_trash, to_bytes("retain"))
  deposit(panel, cleanup_temporary, to_bytes("stale"))
  let before = panel.digest
  cleanup_tick(panel, 9000000000000)
  cleanup_action(panel, "preview")
  cleanup_action(panel, "trash")
  cleanup_action(panel, "apply")
  if panel.ready or panel.digest != before then panic("selection changed") end if
  cleanup_review(panel, "first", true)
  cleanup_commit(panel, "other")
  cleanup_commit(panel, "first")
  if panel.digest != before or panel.ready then panic("caller or replay") end if
  println("Policy and preview checks passed")
end fn

fn schedule_test(panel: cleanup_panel)
  cleanup_review(panel, "test", true)
  if panel.pending.bytes != 6 or panel.pending.trash_bytes != 6 then panic("preserve trash") end if
  let data = read_regular_bytes(panel.directory + "/cleanup.bin", 200).unwrap()
  if from_bytes(data).substr(35, 6) != "retain" then panic("preserve exact payload") end if
  deposit(panel, cleanup_cache, to_bytes("old"))
  cleanup_action(panel, "schedule")
  if panel.cadence != 1 or panel.due <= 0 or panel.ready or panel.include_trash then panic("enable") end if
  let before = panel.digest
  cleanup_tick(panel, panel.due - 1)
  if panel.digest != before then panic("early run") end if
end fn

fn reopen(panel: cleanup_panel)
  if panel.cadence != 1 or panel.due <= 0 or panel.ready or panel.include_trash then panic("reopen") end if
  let due = panel.due
  cleanup_tick(panel, due)
  if panel.message != "Removed 3 B" or panel.due != due + 86400000 then panic("scheduled cleanup") end if
  let after = panel.digest
  cleanup_tick(panel, due)
  if panel.digest != after then panic("repeated deadline") end if
  cleanup_action(panel, "schedule")
  if panel.cadence != 7 then panic("weekly") end if
  cleanup_action(panel, "schedule")
  if panel.cadence != 0 or panel.due != 0 then panic("off") end if
  cleanup_action(panel, "preview")
  if panel.ready then panic("trash included automatically") end if
  cleanup_action(panel, "trash")
  cleanup_action(panel, "preview")
  if panel.pending.trash_bytes != 6 then panic("trash preview") end if
  cleanup_action(panel, "apply")
  if panel.message != "Removed 6 B" or panel.include_trash or panel.ready then panic("manual removal") end if
  println("Schedule, restart and user consent checks passed")
end fn

fn stale(panel: cleanup_panel)
  if panel.cadence != 0 then panic("persistent opt out") end if
  deposit(panel, cleanup_cache, to_bytes("first"))
  cleanup_action(panel, "preview")
  let producer = cleanup_new()
  cleanup_attach(producer, panel.directory, panel.lock_id)
  deposit(producer, cleanup_temporary, to_bytes("second"))
  cleanup_action(panel, "apply")
  if panel.available or panel.ready then panic("stale provider") end if
  cleanup_action(producer, "preview")
  if producer.pending.bytes != 11 then panic("stale mutation") end if
  if not release_file_lock(panel.lock_id).unwrap() then panic("close") end if
  cleanup_action(producer, "apply")
  if producer.available or producer.ready then panic("lost lock") end if
  println("Stale preview and withdrawal checks passed")
end fn

fn main() -> i32
  let mode = arg(0)
  let dir = arg(1)
  let lock = acquire_file_lock(dir + "/settings.lock", mode == "seed").unwrap()
  let panel = cleanup_new()
  cleanup_attach(panel, dir + "/", lock)
  if panel.available or panel.message != "Open a saved profile" then panic("trailing slash") end if
  cleanup_attach(panel, dir, lock)
  if not panel.available then panic(panel.message) end if
  if mode == "seed" then seed(panel)
  else if mode == "schedule" then schedule_test(panel)
  else if mode == "reopen" then reopen(panel)
  else if mode == "stale" then
    stale(panel)
    return 0
  else
    return 2
  end if
  if not release_file_lock(lock).unwrap() then return 1 end if
  return 0
end fn
