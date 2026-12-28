# Storage Cleanup roadmap

The [policy](../code/vessels/cleanup.ny) evaluates scoped object versions.
The [Linux provider](../code/vessels/cleanup_host.ny) compacts a bounded
private store. The console, hosted desktop and [Atoma adapter](../code/atoma.ny)
share the same plan checks. See [ADR 0012](adr/0012-reclaim-retired-objects.md)
for evidence, ownership and failure handling.

## Native milestones

1. Connect a supervised storage producer to kernel reservations and the
   object transaction owner. Cover opens, mappings, pending I/O, committed
   roots and shared extents. Fence uncertainty across service restarts.
2. Publish retired cache and temporary extents directly. Measure physical
   blocks on the allocator and exercise interrupted commits at low free
   space. Add authenticated, per-user trash separately.
3. Bind the packaged verbs to a live Atoma session with OS-issued authority
   and a trusted confirmation surface. Verify withdrawal during a preview
   and loss of the reply after publication.
4. Add a native scheduler and durable receipt history. Retain opt-in scope,
   make missed runs visible and preserve cancellation before publication.

## Toolchain notes

The hosted suite constructs the header in a growable byte array. In the
first tested SDK, appending to the value returned by `to_bytes` left its
length unchanged. Check the NIL resize regression on a refreshed SDK
before depending on that behavior.

The split NIL SDK checks ambiguous imports when building the host.
[ADR 0013](adr/0013-validate-the-profile-suffix-as-text.md) records
the suffix check that keeps profile validation consistent across SDKs.
