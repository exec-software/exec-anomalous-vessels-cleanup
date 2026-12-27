# ADR 0012 — Reclaim only released objects from a reviewed inventory

Accepted for the hosted preview on 2026-12-27.

## Context

A file can disappear from one view while a reader, snapshot or backup
still needs its bytes. A path scan cannot establish ownership or tell
a disposable copy from the last recovery copy. Anomalous currently
proves bounded native document storage. A general native object store
and a live agent dispatcher remain under development.

## Decision

Ship a Ny vessel (system service) package. The host first filters inventory
for disclosure. It supplies the store, view, object, immutable version,
generation, owner, class, payload length and liveness facts. Count only
retired, unprotected versions with exclusive bytes, no pins and no remaining
roots. Refuse ambiguous versions, overflow and exhausted budgets.

Freeze selected scalars in a preview. Require current authority, the same
requester and the same eligible inventory at publication. Consume each
review once. A future native adapter must hold both the storage publication
lock and kernel reservations through settlement. A missing observation
cannot establish zero pins.

The first hosted provider owns immutable retired payloads in one private
profile. A trusted producer hands over the actual bytes. It can submit
retired system cache, expired temporary data or trash already discarded by
that profile's owner. There are no external handles, shared extents, backup
roots or live documents in the spool. Producers keep the original until a
successful handoff. No caller-supplied path selects a file for deletion.

- Settings and the console show logical byte counts before confirmation.
  Trash selection expires on cancellation or use.
- A saved schedule starts off. An active host session can run system-only
  cleanup every 24 or 168 hours. An overdue run advances once from the
  current time. Wall-clock changes can delay or advance the deadline.
- Atoma needs a user request, an active agent session and separate Dimension
  grants to preview and apply. A private provider binds each random ticket
  to one plan, caller and deadline. Recheck attendance and rights on apply.
  The provider returns aggregate counts and no file names.

## Hosted storage

One trusted host serializes access under the existing settings lock. It
controls the private directory and stable ancestors. The optional
`cleanup.bin` has these little-endian fields.

| Bytes | Field |
| --- | --- |
| 0–3 | ASCII `ACL1` |
| 4 | Interval in days, either 0, 1 or 7 |
| 5–12 | Next Unix time in milliseconds as a signed 64-bit integer, zero only when off |
| 13–20 | Positive signed 64-bit publication generation |
| 21 | Record count, up to 64 |
| 22 onward | Each record has a one-byte class (1 cache, 2 temporary, 3 trash), increasing positive signed 64-bit ID, unsigned 32-bit length and exact nonempty payload |
| Final 64 | Lowercase SHA-256 hex over all preceding bytes |

Cap the whole file at 1 MiB. Assign IDs from the next generation. Version
one is immutable. Reject unsafe files, including links. Verify the checksum
and compare it with the open snapshot before applying. This detects
accidental changes. It cannot authenticate a writer. Reopen other panels
after a successful replacement.

Use exclusive creation for the first publication and durable same-directory
replacement thereafter. Publish retained records and the deadline together.
If publication is uncertain, disable the provider until reopened.

## Tradeoffs

Rewriting the spool needs staging space and reads retained bytes. It gives
a single publication point and releases storage without resetting a profile.
It cannot clean arbitrary files or run without enough staging space.
Reported bytes exclude metadata, block rounding and filesystem snapshots.

## Verification

Run `scripts/cleanup.sh smoke` and `scripts/atoma.sh` as described in the
[guide](../../readme.md). Check file allocation, retained bytes, persistence,
stale views, lock loss, malformed records, unattended deletion and replay.
