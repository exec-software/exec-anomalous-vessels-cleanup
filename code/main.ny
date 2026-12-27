# Copyright (C) MMVIII - MMXXVI Execute Software.  All rights reserved.
# SPDX-License-Identifier: MIT
module cleanup_main

import nil.std.core
import nil.std.io
import nil.std.system
import vessels.cleanup_host

# The hosted console uses the same serialized owner and live approval as
# Settings. A pasted plan or a second process cannot authorize a removal.
fn main() -> i32
  let command = try_arg(0).unwrap_or("")
  let dir = try_arg(1).unwrap_or("")
  let trash = try_arg(2).unwrap_or("") == "--include-trash"
  if (command != "preview" and command != "review") or not is_absolute(dir)
      or (arg_count() != 2 and not (arg_count() == 3 and trash)) then
    write_error("Usage: cleanup preview|review /absolute/profile [--include-trash]\n")
    return 2
  end if
  if not is_private_directory(dir).unwrap_or(false) then
    write_error("Select an existing private profile.\n")
    return 1
  end if
  let lock = acquire_file_lock(dir + "/settings.lock", false)
  if lock.is_error() then
    write_error("Profile unavailable. Close the desktop before using the console.\n")
    return 1
  end if
  let panel = cleanup_new()
  cleanup_attach(panel, dir, lock.unwrap())
  if panel.available then cleanup_review(panel, "console", trash) end if
  println(panel.message)
  let mut status: i32 = 0
  if not panel.available then status = 1 end if
  if panel.ready and command == "review" then
    let before = panel.digest
    println("Type CLEAN to permanently remove the selected data. Anything else cancels.")
    if read_line_option().unwrap_or("") == "CLEAN" then
      cleanup_commit(panel, "console")
      println(panel.message)
      if not panel.available or panel.digest == before then status = 1 end if
    else
      println("Cancelled")
    end if
  end if
  if not release_file_lock(lock.unwrap()).unwrap_or(false) then
    write_error("Lock release failed.\n")
    return 1
  end if
  return status
end fn
