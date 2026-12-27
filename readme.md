# Anomalous Storage Cleanup

Storage Cleanup is a Ny system service for [Anomalous](https://github.com/exec-software/exec-anomalous).
It lets a person review retired cache and temporary data, see how many
bytes are eligible and remove them without resetting a profile. Personal
trash is a separate choice for one review. Automatic cleanup starts off.

**Pre-alpha · v1-rc.1.** The Linux-hosted provider reclaims actual storage
in a private, bounded file. Only bytes handed over by a trusted producer
are eligible. An empty profile has nothing to reclaim. The provider never
walks home directories, removes live application data or edits the boot disk.
The native filesystem and live Atoma chat transport are still in development.

![Hosted Settings showing a six-byte test selection, with trash explicitly included and a weekly system schedule](docs/storage.png)

*The hosted integration showing a disposable test profile. Trash and the
weekly schedule have both been enabled for this example.*

## Use the hosted desktop

In the [Anomalous integration branch](https://github.com/exec-software/exec-anomalous/tree/codex/storage-cleanup),
open **Settings → Storage** in a saved Oculus profile. Choose **Preview
cleanup** and read the estimate. **Delete reviewed** applies that selection
once. Leaving Storage cancels the review. **Include my trash once** must
be selected before previewing. Applying a review permanently removes the
selected payloads.

**System schedule** cycles through Off, Daily and Weekly. A signed-in
desktop checks the saved deadline. The schedule covers retired system
cache and temporary data only. A missed deadline triggers one run when
the host is active again.

## Build and verify

Use x86-64 Linux, Bash, GNU coreutils and a NIL Framework host SDK with
`nilbuild`, `nilcompiler`, `nilinterpreter` and `nilstd/`. The runtime needs
private file locks, bounded reads, durable writes and secure random bytes.

```sh
export NIL_SDK=/absolute/path/to/sdk
sh setup.sh --name cleanup
.execute/djinn.an inspect
.execute/djinn.an audit --config djinn.cleanup.nildata
"$NIL_SDK/nilbuild" check --project nil.project.nildata --sdk "$NIL_SDK"
./scripts/cleanup.sh smoke
```

The smoke test creates an isolated profile, checks allocation before and
after cleanup, compares retained bytes, reopens the schedule and tests
refusals. It never opens a real desktop profile.

To inspect an existing profile, close the desktop first so the console can
take the same lock. Replace the example path with your profile directory.

```sh
./scripts/cleanup.sh preview /absolute/profile
./scripts/cleanup.sh review /absolute/profile --include-trash
```

Only `review` can change the store. It asks for the exact word `CLEAN`.

## Integrate a producer or Atoma

Mount this package at `vessels/cleanup`. The [policy](code/vessels/cleanup.ny)
checks an inventory of up to 64 disclosed object versions, refuses ambiguous
identities and freezes the eligible set. Changes to rights, retention,
generation, owner or version invalidate a review.

A trusted host attaches the [provider](code/vessels/cleanup_host.ny) to the
locked profile and calls `exec_anomalous_vessel_cleanup_deposit` only for
retired bytes. The 1 MiB spool contains no live files. Counted payload bytes
can differ from the blocks a filesystem returns to free space. See the
[storage contract](docs/adr/0012-reclaim-retired-objects.md).

The [Reactor declaration](code/cleanup.nildata) exposes `preview` and
`apply`. The [Atoma adapter](code/atoma.ny) requires an explicit request,
a current agent session, separate one-use approvals and a person present
for deletion. It accepts no arbitrary paths. To run the adapter against a
temporary store, use the [Dimension kit with cleanup admission](https://github.com/exec-software/exec-anomalous-dimension/tree/32f0cb08b462cec2c805fa4675911dc7cc3e1211).

```sh
export DIMENSION_DIR=/absolute/path/to/exec-anomalous-dimension
./scripts/atoma.sh
```

[Roadmap](docs/roadmap.md) · [Build notes](seed.md) · [Contributing](docs/agents.md) · [MIT license](license)
