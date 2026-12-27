# Copyright (C) MMVIII - MMXXVI Execute Software.  All rights reserved.
# SPDX-License-Identifier: MIT
module tests.atoma

import nil.std.core
import nil.std.io
import nil.std.system
import nil.std.text
import anomalous.admission
import anomalous.cleanup
import anomalous.warrant
import vessels.cleanup
import vessels.cleanup_host
import atoma

fn require(ok: bool, reason: text)
  if not ok then panic(reason) end if
end fn

fn caller() -> admission_subject
  return admission_subject {
    principal_id: "user-1", session_id: "login-1", actor: actor_agent,
    context_id: "desktop", instance_id: "atoma", target_id: "profile-1", target_generation: 4
  }
end fn

fn context(source: text) -> cleanup_atoma_context
  return cleanup_atoma_context {
    source: source, subject: caller(), incarnation: "binding-1", requested: true,
    system_right: true, trash_right: false, attended: true, now: 11
  }
end fn

fn review(host: cleanup_atoma_provider, live: cleanup_atoma_context, trash: bool) -> cleanup_atoma_reply
  let grant = cleanup_preview_issue(live.source, live.subject, trash, true, 10, 20)
  require(grant.verdict.allowed, "test preview grant")
  return exec_anomalous_vessel_cleanup_atoma_preview(host, live, grant.grant, trash)
end fn

fn apply_plan(host: cleanup_atoma_provider, live: cleanup_atoma_context, ticket: text) -> cleanup_atoma_reply
  let grant = cleanup_apply_issue(live.source, live.subject, ticket, true, 11, 30)
  require(grant.verdict.allowed, "test apply grant")
  return exec_anomalous_vessel_cleanup_atoma_apply(host, live, grant.grant, ticket)
end fn

fn reject(host: cleanup_atoma_provider, source: text, changed: cleanup_atoma_context, trash: bool)
  let live = context(source)
  live.trash_right = trash
  let plan = review(host, live, trash)
  require(plan.ok and plan.ticket != "", "preview before refusal")
  let denied = apply_plan(host, changed, plan.ticket)
  require(not denied.ok and denied.bytes == 0 and denied.ticket == "", "unexpected dispatch")
  require(not apply_plan(host, live, plan.ticket).ok, "failed ticket reused with fresh approval")
end fn

fn check_denials(host: cleanup_atoma_provider, source: text)
  let mut changed = context(source)
  changed.requested = false
  require(not review(host, changed, false).ok, "unsolicited preview")
  reject(host, source, changed, false)
  changed = context(source)
  changed.system_right = false
  require(not review(host, changed, false).ok, "missing read authority")
  reject(host, source, changed, false)
  changed = context(source)
  require(not review(host, changed, true).ok, "missing trash authority")
  reject(host, source, changed, true)
  changed = context(source)
  changed.attended = false
  reject(host, source, changed, false)
  changed = context(source)
  changed.subject.principal_id = "user-2"
  reject(host, source, changed, false)
  changed = context(source)
  changed.subject.target_generation = 5
  reject(host, source, changed, false)
  changed = context(source)
  changed.subject.actor = actor_person
  reject(host, source, changed, false)
  changed = context(source + "\n")
  reject(host, source, changed, false)
  changed = context(source)
  changed.now = 20
  reject(host, source, changed, false)
end fn

fn main() -> i32
  require(arg_count() == 2, "declaration and private profile required")
  let source = from_bytes(read_regular_bytes(arg(0), 65536).unwrap())
  let directory = arg(1)
  let lock = acquire_file_lock(directory + "/settings.lock", true).unwrap()
  let ui = cleanup_new()
  cleanup_attach(ui, directory, lock)
  require(ui.available, ui.message)
  require(exec_anomalous_vessel_cleanup_deposit(ui, cleanup_cache, to_bytes("cache")), "cache")
  require(exec_anomalous_vessel_cleanup_deposit(ui, cleanup_trash, to_bytes("saved")), "trash")
  let live = context(source)
  let session = start_admission_session(live.subject, live.incarnation, "public-1")
  let host = exec_anomalous_vessel_cleanup_atoma_open(directory, lock, session, source)
  cleanup_review(ui, "settings", true)
  let before = ui.digest
  check_denials(host, source)
  require(ui.ready and ui.channel == "settings" and ui.pending.bytes == 10, "agent changed Settings review")
  let initial = review(host, live, false)
  require(initial.ok and initial.bytes == 5 and initial.trash_bytes == 0, "cache-only preview")
  let replacement = review(host, live, false)
  require(replacement.ticket != initial.ticket and replacement.ticket.len() == 32, "ticket reused")
  require(not apply_plan(host, live, initial.ticket).ok, "superseded preview")
  let unapproved = cleanup_apply_issue(source, live.subject, replacement.ticket, false, 11, 20)
  require(not exec_anomalous_vessel_cleanup_atoma_apply(host, live, unapproved.grant, replacement.ticket).ok,
    "denied approval")
  require(not apply_plan(host, live, replacement.ticket).ok, "failed apply replay")
  let stale = review(host, live, false)
  require(exec_anomalous_vessel_cleanup_deposit(ui, cleanup_temporary, to_bytes("tmp")), "concurrent write")
  require(not apply_plan(host, live, stale.ticket).ok, "new inventory substituted")
  let selected = review(host, live, false)
  require(selected.ok and selected.bytes == 8 and selected.trash_bytes == 0, "changed preview")
  let permission = cleanup_apply_issue(source, live.subject, selected.ticket, true, 11, 20)
  let applied = exec_anomalous_vessel_cleanup_atoma_apply(host, live, permission.grant, selected.ticket)
  require(applied.ok and applied.bytes == 8 and applied.trash_bytes == 0, applied.message)
  require(not exec_anomalous_vessel_cleanup_atoma_apply(host, live, permission.grant, selected.ticket).ok,
    "grant replay")
  require(not apply_plan(host, live, selected.ticket).ok, "reissued ticket")
  cleanup_attach(ui, directory, lock)
  require(ui.available and ui.digest != before, "reopen after committed cleanup")
  let empty = review(host, live, false)
  require(empty.ok and empty.ticket == "" and empty.bytes == 0, "empty review became actionable")
  live.trash_right = true
  let trash = review(host, live, true)
  require(trash.ok and trash.bytes == 5 and trash.trash_bytes == 5, "trash was not retained")
  let removed = apply_plan(host, live, trash.ticket)
  require(removed.ok and removed.trash_bytes == 5 and removed.bytes == 5, "explicit trash apply")
  cleanup_attach(ui, directory, lock)
  cleanup_review(ui, "settings", true)
  require(ui.available and not ui.ready and ui.pending.bytes == 0, "trash remained")
  require(exec_anomalous_vessel_cleanup_deposit(ui, cleanup_cache, to_bytes("more")), "new cache")
  let last = review(host, live, false)
  require(last.ticket != "", "preview before withdrawal")
  live.incarnation = "binding-2"
  require(not apply_plan(host, live, last.ticket).ok, "changed session incarnation")
  require(not session.active, "session not retired")
  require(release_file_lock(lock).unwrap(), "release lock")
  println("Atoma cleanup passed with a private profile, scoped approvals and one-use tickets")
  return 0
end fn
