# Copyright (C) MMVIII - MMXXVI Execute Software.  All rights reserved.
# SPDX-License-Identifier: MIT
module atoma

import nil.std.core
import nil.std.security
import anomalous.admission
import anomalous.cleanup
import anomalous.warrant
import vessels.cleanup_host

# All fields come from a trusted serialized host, never from the agent.
# The host resolves identity, request, current rights and time at dispatch.
pub struct cleanup_atoma_context
  source: text
  subject: admission_subject
  incarnation: text
  requested: bool
  system_right: bool
  trash_right: bool
  attended: bool
  now: i64
end struct

# Only the reply crosses the host boundary. Keep this binding private,
# including the panel, which must never alias a Settings review.
pub class cleanup_atoma_provider
  session: admission_session
  source: text
  directory: text
  lock_id: i64
  panel: cleanup_panel
  ticket: text
  reviewed_at: i64
  expires: i64
end class

pub struct cleanup_atoma_reply
  ok: bool
  message: text
  ticket: text
  bytes: i64
  trash_bytes: i64
end struct

pub fn exec_anomalous_vessel_cleanup_atoma_open(
  directory: text, lock_id: i64, session: admission_session, source: text
) -> cleanup_atoma_provider
  return cleanup_atoma_provider {
    session: session, source: source, directory: directory, lock_id: lock_id, panel: cleanup_new(),
    ticket: "", reviewed_at: 0, expires: 0
  }
end fn

fn refused(message: text) -> cleanup_atoma_reply
  return cleanup_atoma_reply { ok: false, message: message, ticket: "", bytes: 0, trash_bytes: 0 }
end fn

fn current(provider: cleanup_atoma_provider, live: cleanup_atoma_context, trash: bool) -> bool
  return admission_session_current(provider.session, live.incarnation, live.subject)
      and live.source == provider.source and live.subject.actor == actor_agent
      and live.requested and live.system_right and (not trash or live.trash_right)
end fn

# The host issues the grant independently with cleanup_preview_issue.
# A new preview replaces the old ticket, even if it finds nothing.
pub fn exec_anomalous_vessel_cleanup_atoma_preview(
  provider: cleanup_atoma_provider, live: cleanup_atoma_context, grant: admission, include_trash: bool
) -> cleanup_atoma_reply
  let mut held = provider
  held.ticket = ""
  held.panel = cleanup_new()
  let verdict = cleanup_preview_consume(grant, live.source, live.subject, include_trash, live.now, live.attended)
  if not verdict.allowed then return refused(verdict.because) end if
  if not current(held, live, include_trash) then return refused("Preview request is no longer authorized.") end if
  let ticket = random_hex(16).unwrap_or("")
  if ticket.len() != 32 then return refused("Cannot allocate a cleanup ticket.") end if
  let panel = held.panel
  cleanup_attach(panel, held.directory, held.lock_id)
  if not panel.available then return refused(panel.message) end if
  cleanup_review(panel, "atoma." + ticket, include_trash)
  if not panel.available then return refused(panel.message) end if
  if panel.ready then
    held.ticket = ticket
    held.reviewed_at = live.now
    held.expires = grant.expires
  end if
  return cleanup_atoma_reply {
    ok: true, message: panel.message, ticket: held.ticket,
    bytes: panel.pending.bytes, trash_bytes: panel.pending.trash_bytes
  }
end fn

# Present the exact reviewed ticket and a fresh cleanup_apply_issue grant.
# Spend matching tickets before any provider call, including failed writes.
pub fn exec_anomalous_vessel_cleanup_atoma_apply(
  provider: cleanup_atoma_provider, live: cleanup_atoma_context, grant: admission, ticket: text
) -> cleanup_atoma_reply
  let mut held = provider
  let verdict = cleanup_apply_consume(grant, live.source, live.subject, ticket, live.now, live.attended)
  if ticket == "" or ticket != held.ticket then return refused("Unknown or spent cleanup ticket.") end if
  held.ticket = ""
  let panel = held.panel
  held.panel = cleanup_new()
  if not verdict.allowed then return refused(verdict.because) end if
  if not current(held, live, panel.reviewed_trash) or not panel.ready or not live.attended
      or grant.issued < held.reviewed_at or live.now < held.reviewed_at or live.now >= held.expires then
    return refused("Cleanup approval or preview is no longer current.")
  end if
  let before = panel.digest
  let bytes = panel.pending.bytes
  let trash_bytes = panel.pending.trash_bytes
  cleanup_commit(panel, "atoma." + ticket)
  if not panel.available or panel.digest == before then return refused(panel.message) end if
  return cleanup_atoma_reply {
    ok: true, message: panel.message, ticket: "", bytes: bytes, trash_bytes: trash_bytes
  }
end fn
