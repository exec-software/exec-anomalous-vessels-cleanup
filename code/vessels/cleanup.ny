# Copyright (C) MMVIII - MMXXVI Execute Software.  All rights reserved.
# SPDX-License-Identifier: MIT
module vessels.cleanup

import nil.std.core

# Input from a trusted storage owner after filtering for disclosure. A version
# can be retired yet still live through another view, open handle or backup.
pub const cleanup_cache: i64 = 1
pub const cleanup_temporary: i64 = 2
pub const cleanup_trash: i64 = 3
pub const cleanup_limit: i64 = 64

pub struct cleanup_object
  store: i64
  view: i64
  object_id: i64
  version: i64
  generation: i64
  owner: i64
  kind: i64
  bytes: i64
  retired: bool
  protected: bool
  pins: i64
  roots: i64
  exclusive: bool
end struct

pub struct cleanup_request
  profile: i64
  system_right: bool
  trash_right: bool
  include_trash: bool
  scheduled: bool
end struct

pub struct cleanup_plan
  targets: array<cleanup_object>
  bytes: i64
  trash_bytes: i64
end struct

# Zero denotes system provenance. Unknown classes, counts and owners are
# never interpreted as evidence that a file can be released.
pub fn exec_anomalous_vessel_cleanup_eligible(row: cleanup_object, request: cleanup_request) -> bool
  if request.profile <= 0 or row.store <= 0 or row.view <= 0 or row.object_id <= 0
      or row.version <= 0 or row.generation <= 0 or row.bytes <= 0 or row.protected
      or not row.retired or row.pins != 0 or row.roots != 0 or not row.exclusive then
    return false
  end if
  if row.kind == cleanup_trash then
    return row.owner == request.profile and request.trash_right and request.include_trash
        and not request.scheduled
  end if
  return row.owner == 0 and request.system_right
      and (row.kind == cleanup_cache or row.kind == cleanup_temporary)
end fn

# Ny record values can alias the producer. Freeze every scalar independently.
fn freeze(row: cleanup_object) -> cleanup_object
  return cleanup_object {
    store: row.store, view: row.view, object_id: row.object_id, version: row.version,
    generation: row.generation, owner: row.owner, kind: row.kind, bytes: row.bytes,
    retired: row.retired, protected: row.protected, pins: row.pins,
    roots: row.roots, exclusive: row.exclusive
  }
end fn

fn same_version(a: cleanup_object, b: cleanup_object) -> bool
  return a.store == b.store and a.object_id == b.object_id and a.version == b.version
end fn

pub fn exec_anomalous_vessel_cleanup_preview(
  inventory: array<cleanup_object>,
  request: cleanup_request
) -> Result<cleanup_plan, text>
  if inventory.len() > cleanup_limit then return Result.Error("inventory_limit") end if
  let targets: array<cleanup_object> = []
  let mut total: i64 = 0
  let mut trash: i64 = 0
  let mut i: i64 = 0
  for row in inventory
    # Ambiguous claims, including a competing live alias, invalidate the batch.
    let mut j: i64 = 0
    while j < i
      if same_version(row, inventory[j]) then return Result.Error("duplicate_version") end if
      j = j + 1
    end while
    i = i + 1
    if exec_anomalous_vessel_cleanup_eligible(row, request) then
      if row.bytes > 9223372036854775807 - total then return Result.Error("size_overflow") end if
      total = total + row.bytes
      if row.kind == cleanup_trash then trash = trash + row.bytes end if
      targets.push(freeze(row))
    end if
  end for
  return Result.Ok(cleanup_plan { targets: targets, bytes: total, trash_bytes: trash })
end fn

# The owner holds reservations until publication. A newly eligible object is
# never substituted for a reviewed one. Callers separately bind the actor.
pub fn exec_anomalous_vessel_cleanup_revalidate(
  plan: cleanup_plan,
  current: array<cleanup_object>,
  request: cleanup_request
) -> bool
  let checked = exec_anomalous_vessel_cleanup_preview(current, request)
  if checked.is_error() then return false end if
  let fresh = checked.unwrap()
  if plan.targets.len() != fresh.targets.len() or plan.bytes != fresh.bytes
      or plan.trash_bytes != fresh.trash_bytes then return false end if
  let mut i: i64 = 0
  for row in plan.targets
    let live = fresh.targets[i]
    if not same_version(row, live) or row.view != live.view or row.generation != live.generation
        or row.kind != live.kind or row.owner != live.owner or row.bytes != live.bytes then return false end if
    i = i + 1
  end for
  return true
end fn
