# Copyright (C) MMVIII - MMXXVI Execute Software.  All rights reserved.
# SPDX-License-Identifier: MIT
module vessels.cleanup_host

import nil.std.core
import nil.std.datetime
import nil.std.io
import nil.std.text
import vessels.cleanup

# A serialized host owns one private profile. Only retired payloads enter
# the spool. Keep handles and pending plans inside the host.
const store_limit: i64 = 1048576
const latest: i64 = 9223372036854775807
const header: i64 = 22
const row_header: i64 = 13

pub struct cleanup_panel
  message: text
  ready: bool
  include_trash: bool
  cadence: i64
  available: bool
  due: i64
  directory: text
  lock_id: i64
  digest: text
  pending: cleanup_plan
  channel: text
  reviewed_trash: bool
end struct

struct cleanup_snapshot
  body: array<u8>
  generation: i64
  cadence: i64
  due: i64
  rows: array<cleanup_object>
  digest: text
end struct

fn empty_plan() -> cleanup_plan
  let rows: array<cleanup_object> = []
  return cleanup_plan { targets: rows, bytes: 0, trash_bytes: 0 }
end fn

pub fn cleanup_new() -> cleanup_panel
  return cleanup_panel {
    message: "Open a saved profile", ready: false, include_trash: false, cadence: 0,
    available: false, due: 0, directory: "", lock_id: 0, digest: "",
    pending: empty_plan(), channel: "", reviewed_trash: false
  }
end fn

fn cancel(panel: cleanup_panel)
  panel.ready = false
  panel.include_trash = false
  panel.reviewed_trash = false
  panel.pending = empty_plan()
  panel.channel = ""
end fn

fn refuse(panel: cleanup_panel, reason: text)
  cancel(panel)
  panel.available = false
  panel.message = reason
end fn

fn held(panel: cleanup_panel) -> bool
  return panel.available and panel.lock_id > 0 and file_lock_is_held(panel.lock_id).unwrap_or(false)
      and is_private_directory(panel.directory).unwrap_or(false)
      and is_private_regular_file(panel.directory + "/settings.lock").unwrap_or(false)
end fn

fn fresh() -> cleanup_snapshot
  let rows: array<cleanup_object> = []
  let body: array<u8> = [65 as u8, 67 as u8, 76 as u8, 49 as u8]
  while body.len() < header
    body.push(0 as u8)
  end while
  return cleanup_snapshot { body: body, generation: 0, cadence: 0, due: 0, rows: rows, digest: "" }
end fn

fn known(kind: i64) -> bool
  return kind == cleanup_cache or kind == cleanup_temporary or kind == cleanup_trash
end fn

# Stored payloads are exclusively owned and immutable. The hosted spool
# has no external views, pins or shared extents. One profile is one scope.
fn decode(data: array<u8>) -> Result<cleanup_snapshot, text>
  let limit = data.len() - 64
  if limit < header or data.len() > store_limit or (data[0] as i32) != 65 or (data[1] as i32) != 67
      or (data[2] as i32) != 76 or (data[3] as i32) != 49 then return Result.Error("Invalid cleanup store") end if
  let store = fresh()
  let body: array<u8> = []
  let mut cursor: i64 = 0
  while cursor < limit
    body.push(data[cursor])
    cursor = cursor + 1
  end while
  let digest = sha256_hex(body).unwrap_or("")
  if digest.len() != 64 then return Result.Error("Checksum unavailable") end if
  cursor = 0
  while cursor < 64
    if data[limit + cursor] != (byte_at(digest, cursor) as u8) then return Result.Error("Cleanup checksum failed") end if
    cursor = cursor + 1
  end while
  store.body = body
  store.digest = digest
  store.cadence = data[4] as i64
  store.due = read_i64_le(data, 5, limit).unwrap_or(-1)
  store.generation = read_i64_le(data, 13, limit).unwrap_or(-1)
  let count = data[21] as i64
  if store.generation <= 0 or count > cleanup_limit or store.due < 0
      or (store.cadence != 0 and store.cadence != 1 and store.cadence != 7)
      or (store.cadence == 0) != (store.due == 0) then return Result.Error("Invalid cleanup settings") end if
  cursor = header
  let mut previous: i64 = 0
  while store.rows.len() < count
    if limit - cursor < row_header then return Result.Error("Truncated record") end if
    let kind = data[cursor] as i64
    let id = read_i64_le(data, cursor + 1, limit).unwrap_or(-1)
    let size = read_u32_le(data, cursor + 9, limit).unwrap_or(-1)
    cursor = cursor + row_header
    if not known(kind) or id <= previous or id > store.generation or size <= 0
        or size > limit - cursor then return Result.Error("Invalid cleanup record") end if
    let mut owner: i64 = 0
    if kind == cleanup_trash then owner = 1 end if
    store.rows.push(cleanup_object {
      store: 1, view: 1, object_id: id, version: 1, generation: store.generation,
      kind: kind, owner: owner, bytes: size, retired: true, protected: false,
      pins: 0, roots: 0, exclusive: true
    })
    previous = id
    cursor = cursor + size
  end while
  if cursor != limit then return Result.Error("Unexpected cleanup data") end if
  return Result.Ok(store)
end fn

fn load_store(panel: cleanup_panel, opening: bool) -> Result<cleanup_snapshot, text>
  if not held(panel) then return Result.Error("Profile lock lost") end if
  let path = panel.directory + "/cleanup.bin"
  let private = is_private_regular_file(path)
  # Missing or inaccessible entries permit only exclusive creation.
  if private.is_error() and panel.digest == "" and not exists(path) then return Result.Ok(fresh()) end if
  if not private.unwrap_or(false) then return Result.Error("Unsafe cleanup store") end if
  let bytes = read_regular_bytes(path, store_limit)
  if bytes.is_error() then return Result.Error("Cleanup read failed") end if
  let loaded = decode(bytes.unwrap())
  if loaded.is_error() then return Result.Error(loaded.unwrap_error()) end if
  if not opening and loaded.unwrap().digest != panel.digest then
    return Result.Error("Storage changed. Reopen profile")
  end if
  return loaded
end fn

pub fn cleanup_attach(panel: cleanup_panel, directory: text, lock_id: i64)
  cancel(panel)
  panel.directory = directory
  panel.lock_id = lock_id
  panel.cadence = 0
  panel.due = 0
  panel.digest = ""
  panel.available = is_absolute(directory) and not nil::std::text::ends_with(directory, "/")
  if not panel.available then
    panel.message = "Open a saved profile"
    return
  end if
  let loaded = load_store(panel, true)
  if loaded.is_error() then
    refuse(panel, loaded.unwrap_error())
    return
  end if
  let store = loaded.unwrap()
  panel.cadence = store.cadence
  panel.due = store.due
  panel.digest = store.digest
  panel.message = "Review before cleaning"
end fn

fn publish(panel: cleanup_panel, store: cleanup_snapshot, body: array<u8>, count: i64) -> bool
  if store.generation == latest or body.len() + 64 > store_limit or count < 0 or count > cleanup_limit then
    panel.message = "Cleanup store full"
    return false
  end if
  body[4] = store.cadence as u8
  body[21] = count as u8
  if write_i64_le(body, 5, header, store.due).is_error()
      or write_i64_le(body, 13, header, store.generation + 1).is_error() then
    refuse(panel, "Invalid cleanup header")
    return false
  end if
  let digest = sha256_hex(body).unwrap_or("")
  if digest.len() != 64 then
    refuse(panel, "Checksum unavailable")
    return false
  end if
  for b in to_bytes(digest)
    body.push(b)
  end for
  if not held(panel) or store.digest != panel.digest then
    refuse(panel, "Profile changed")
    return false
  end if
  let path = panel.directory + "/cleanup.bin"
  if not write_bytes_durable(path, body, store.digest != "").unwrap_or(false) then
    refuse(panel, "Write uncertain. Reopen profile")
    return false
  end if
  panel.digest = digest
  panel.cadence = store.cadence
  panel.due = store.due
  return true
end fn

# Only a trusted producer can hand over a retired object. On error retain
# the original. There is no filename or live-handle input.
pub fn exec_anomalous_vessel_cleanup_deposit(panel: cleanup_panel, kind: i64, payload: array<u8>) -> bool
  if not known(kind) or payload.len() <= 0 or payload.len() > store_limit then return false end if
  let loaded = load_store(panel, false)
  if loaded.is_error() then
    refuse(panel, loaded.unwrap_error())
    return false
  end if
  let store = loaded.unwrap()
  let body = store.body
  let offset = body.len()
  if store.generation == latest or store.rows.len() >= cleanup_limit
      or offset + row_header + payload.len() + 64 > store_limit then return false end if
  body.push(kind as u8)
  while body.len() < offset + row_header
    body.push(0 as u8)
  end while
  if write_i64_le(body, offset + 1, body.len(), store.generation + 1).is_error()
      or write_u32_le(body, offset + 9, body.len(), payload.len()).is_error() then return false end if
  for b in payload
    body.push(b)
  end for
  cancel(panel)
  if not publish(panel, store, body, store.rows.len() + 1) then return false end if
  panel.message = "Review before cleaning"
  return true
end fn

fn request(trash: bool, scheduled: bool) -> cleanup_request
  return cleanup_request { profile: 1, system_right: true, trash_right: trash,
    include_trash: trash, scheduled: scheduled }
end fn

pub fn cleanup_review(panel: cleanup_panel, channel: text, trash: bool)
  cancel(panel)
  let loaded = load_store(panel, false)
  if loaded.is_error() then
    refuse(panel, loaded.unwrap_error())
    return
  end if
  let preview = exec_anomalous_vessel_cleanup_preview(loaded.unwrap().rows, request(trash, false))
  if preview.is_error() then
    refuse(panel, "Invalid inventory")
    return
  end if
  let plan = preview.unwrap()
  if plan.bytes == 0 then
    panel.message = "Nothing to clean"
    return
  end if
  panel.pending = plan
  panel.channel = channel
  panel.reviewed_trash = trash
  panel.include_trash = trash
  panel.ready = true
  panel.message = Convert.i64_to_text(plan.bytes) + " B selected"
  if plan.trash_bytes > 0 then
    panel.message = panel.message + " (" + Convert.i64_to_text(plan.trash_bytes) + " B trash)"
  end if
end fn

# Publish removal and the next deadline together. Preserve retained bytes.
fn compact(panel: cleanup_panel, store: cleanup_snapshot, plan: cleanup_plan, rights: cleanup_request)
  if not exec_anomalous_vessel_cleanup_revalidate(plan, store.rows, rights) then
    panel.message = "Review again"
    return
  end if
  let body = fresh().body
  let mut cursor: i64 = header
  let mut index: i64 = 0
  for row in store.rows
    let stop = cursor + row_header + row.bytes
    if index < plan.targets.len() and plan.targets[index].object_id == row.object_id then
      index = index + 1
      cursor = stop
    else
      while cursor < stop
        body.push(store.body[cursor])
        cursor = cursor + 1
      end while
    end if
  end for
  if index != plan.targets.len() then
    refuse(panel, "Review mismatch")
    return
  end if
  if publish(panel, store, body, store.rows.len() - index) then
    panel.message = "Removed " + Convert.i64_to_text(plan.bytes) + " B"
  end if
end fn

pub fn cleanup_commit(panel: cleanup_panel, channel: text)
  let valid = panel.ready and panel.channel == channel and panel.reviewed_trash == panel.include_trash
  let rights = request(panel.reviewed_trash, false)
  let plan = panel.pending
  cancel(panel)
  if not valid then
    panel.message = "Review again"
    return
  end if
  let loaded = load_store(panel, false)
  if loaded.is_error() then
    refuse(panel, loaded.unwrap_error())
    return
  end if
  compact(panel, loaded.unwrap(), plan, rights)
end fn

fn schedule(panel: cleanup_panel, at_ms: i64)
  cancel(panel)
  let loaded = load_store(panel, false)
  if loaded.is_error() then
    refuse(panel, loaded.unwrap_error())
    return
  end if
  let store = loaded.unwrap()
  let mut days: i64 = 0
  if store.cadence == 0 then days = 1 end if
  if store.cadence == 1 then days = 7 end if
  store.cadence = days
  store.due = 0
  if days > 0 then
    if at_ms <= 0 or at_ms > latest - days * 86400000 then
      panel.message = "Check system time"
      return
    end if
    store.due = at_ms + days * 86400000
  end if
  if publish(panel, store, store.body, store.rows.len()) then panel.message = "Schedule saved" end if
end fn

pub fn cleanup_tick(panel: cleanup_panel, now_ms: i64)
  if not panel.available or panel.cadence == 0 or now_ms < panel.due then return end if
  let loaded = load_store(panel, false)
  if loaded.is_error() then
    refuse(panel, loaded.unwrap_error())
    return
  end if
  let store = loaded.unwrap()
  if store.cadence == 0 or now_ms < store.due or now_ms > latest - store.cadence * 86400000 then return end if
  cancel(panel)
  store.due = now_ms + store.cadence * 86400000
  let rights = request(false, true)
  let preview = exec_anomalous_vessel_cleanup_preview(store.rows, rights)
  if preview.is_error() then
    refuse(panel, "Invalid inventory")
    return
  end if
  compact(panel, store, preview.unwrap(), rights)
end fn

pub fn cleanup_action(panel: cleanup_panel, action: text)
  if not panel.available then return end if
  if action == "trash" then
    let selected = not panel.include_trash
    cancel(panel)
    panel.include_trash = selected
    panel.message = "Review before cleaning"
  else if action == "preview" then
    cleanup_review(panel, "settings", panel.include_trash)
  else if action == "apply" then
    cleanup_commit(panel, "settings")
  else if action == "schedule" then
    schedule(panel, now())
  else if action == "cancel" then
    cancel(panel)
    panel.message = "Review before cleaning"
  end if
end fn
