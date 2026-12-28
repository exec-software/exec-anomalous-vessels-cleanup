# ADR 0013 — Check the profile suffix as text

Accepted for the hosted preview on 2026-12-28.

## Context

The host imports both `nil.std.io` and `nil.std.text`. Each exports
`ends_with`. The current NIL compiler rejects a call that could select
either function. Cleanup needs to reject the literal trailing slash before
opening the store.

## Decision

Call `nil::std::text::ends_with` explicitly in `cleanup_attach`. Keep
the absolute path check and the refusal before loading any data.

## Consequences

This relies on the text module by name. It keeps the existing input
contract and leaves the lock, scheduler and stored bytes unchanged.
Normalizing the path instead would accept a spelling the host rejects.

## Verification

With `NIL_SDK` set, run `./scripts/cleanup.sh smoke`. It checks that a
profile ending in a slash is refused and that the same locked directory
without the slash opens. Run `./scripts/atoma.sh` with a compatible
Dimension checkout to exercise the approval and withdrawal paths.
