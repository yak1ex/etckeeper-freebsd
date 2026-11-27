# Integration robustness, 2026-11-26

Task: T003. Tested on the disposable T002 QEMU TCG guest, FreeBSD kernel and
userland 15.1-RELEASE amd64, as root. GNU Make 4.4.1, Bats 1.13.0, Git 2.56.1,
Perl 5.42.3, pkg 2.9.2, FreeBSD clang 19.1.7.

## Source and isolation

Transferred `git archive HEAD` at `0a27eb9`, then overlaid the working-tree
versions of `test-etckeeper`, the three pkgng shell wrappers, `etckeeper.c`,
both commit hooks, and the two new focused tests. This was a working-tree run,
not an exact revision run. Archive extraction preserved the README symlink;
shell scripts retained executable permissions. No etckeeper installation or
package operation was performed. The guest's provisioned sshd required
`service sshd onestart` after boot.

Focused tests substitute installed command/cache paths in private copies and
use synthetic configuration. The baseline isolates HOME, Git configuration,
and its repository through `tools/freebsd-baseline.sh`.

Host and guest SHA-256 matched for:

| File | SHA-256 |
| --- | --- |
| `pkgng/etckeeper.c` | `c0828dce18b8c34585b477b78f8ff4b630695c4bb2bf8f44d49e03704dacccc2` |
| `tools/test-pkgng.bats` | `00f26b6152369b3b73851c83c0bbd920392280c08cc04f2fa926370b3f020660` |
| `tools/test-pkgng-plugin.sh` | `2c80344ea5e312f6ab00ea275fe0e9e3f4d33adda9d7f90763bb65f3dae626fc` |

## Commands and results

From the guest source directory:

```sh
bats tools/test-pkgng.bats
sh tools/test-pkgng-plugin.sh
SOURCE_REVISION=0a27eb9-plus-T003-working-tree sh tools/freebsd-baseline.sh
```

- Focused Bats: all 7 passed, without warnings in the final run. Coverage:
  both wrappers' argument boundaries (including empty arguments and wildcards),
  ordering, pre-hook abort, package and post-hook failures, missing executable,
  commit-hook success/failure/clean-tree behavior, directory fail-fast versus
  post-hook continuation, and snapshot retention/cleanup.
- Plugin harness: compiled the actual plugin source with a stub pkg API and
  controlled spawn/wait responses. Success, EINTR retry, nonzero child exit,
  signal termination, wait failure, and spawn failure passed. All four fatal
  cases emitted a diagnostic. This is a mock process/API test on FreeBSD.
- Existing suite: 10 passed, 1 intentionally skipped debug test; exit status 0.
  Resolving root's primary group removes the former `root:root` fixture failure.
- FreeBSD `sh -n` passed for the three changed pkgng shell scripts, both commit
  hooks, and the plugin harness. Host Cygwin syntax checks and `git diff --check`
  also passed.

Raw focused, plugin, and baseline logs are retained outside Git under
`%LOCALAPPDATA%\etckeeper-freebsd-vm\t003-evidence-2026-11-26`.

## Limits and follow-up

`cd pkgng && make` failed: the baseline guest lacks `pkgconf` and `pkg.h`.
No dependency was added. The mock harness does not establish compatibility
with the installed pkg development API or prove live package lifecycle behavior.
Complete native plugin build and package lifecycle verification with T004's
integration environment before relying on those paths.

Source inspection of sibling pkg revision `248f44a0a`,
`libpkg/plugins.c:pkg_plugin_hook_exec`, shows that callback return values are
discarded. Plugin diagnostics make child failure visible, but cannot promise
that pkg aborts. The wrappers explicitly enforce pre-hook abort themselves.

The existing `unclean` command convention treats any nonzero result as clean;
distinguishing VCS errors from clean status is outside these focused changes.
Legacy warning-only commit behavior for other package managers is preserved.
Retained snapshots support investigation; no automatic recovery, concurrent
transaction isolation, or rollback is claimed. Those coordination concerns
belong to T004. Hardlink preservation remains candidate C001.
