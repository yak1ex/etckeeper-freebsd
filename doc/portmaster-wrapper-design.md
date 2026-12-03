# Investigation: etckeeper-portmaster

Scope: one logical etckeeper transaction around an unmodified portmaster.
This is the original proposed design based on local source inspection.
The implementation and its conservative interruption policy are documented in
[the wrapper guide](portmaster-wrapper.md); see `TASKS.md` for validation status. One transaction means one operation boundary; it
does not provide rollback or atomic commits across repositories.

## Recommended interface

Install `/usr/local/sbin/etckeeper-portmaster`, invoked as root, for example:

```sh
sudo /usr/local/sbin/etckeeper-portmaster -a
```

Pass every argument unchanged with `"$@"` to the real
`/usr/local/sbin/portmaster`. Do not replace portmaster, change PATH resolution,
or set its internal `PM_PARENT_PID`. Its recursive invocations resolve its
own real path and remain inside the outer wrapper's lifetime.

Require root for the initial version. Supporting portmaster's non-root
`PM_SU_CMD` mode would complicate hook privileges and environment propagation.
All portmaster options remain portmaster options. Informational or dry-run
invocations also enter the transaction initially; document that their preflight
can commit existing configuration changes. Avoid maintaining a partial copy
of portmaster's option parser to guess whether an invocation is read-only.

## Execution sequence

1. Load etckeeper configuration, freeze the target directory list, validate
   all repositories and required executables, and acquire an exclusive lock.
   Reject an empty directory list and unfinished recovery state.
2. Create a root-only transaction directory containing the original argument
   record, target list, initial package list, per-directory progress and phase.
   Use a safely encoded argument record, never a command string evaluated by sh.
3. Run pre-install handling for every target. Abort before portmaster if any
   target fails. Verify repositories are clean after preflight, because the
   current pre-install script warns rather than fails on a failed commit.
4. Export a transaction identifier only to the portmaster child, then run the
   real portmaster synchronously with its terminal input/output preserved.
5. After portmaster and its modifying children have finished, run finalization
   for every target, even after a nonzero portmaster exit. Do not stop processing
   other repositories when one fails. Record the portmaster outcome in messages.
6. Verify final commits, retain state on failure, and remove snapshots only
   after all targets have completed successfully. Release the lock.

Existing user changes may produce a preliminary commit per repository, as
ordinary pre-install does today. Final commits occur only where configuration
or tracked metadata changed. A package-only operation need not create a commit.
Changes by unrelated administrators during the run can be included; the wrapper
cannot attribute filesystem writes to portmaster precisely.

## Suppress nested hooks at the common entry point

Both `pkgng/etckeeper.c` and the ports register/delete wrappers call
`pkgng/etckeeper-dirs`. Add transaction awareness there before either command
dispatch or package-list cleanup:

- An inherited transaction identifier matching the active root-owned state
  makes nested pre-install/post-install calls return success without changing
  snapshots, committing, or cleaning files.
- The outer wrapper calls its own pre/post handling without that suppression
  identifier. Do not put an inherited bypass flag into the portmaster process.
- Match an active transaction, not merely a boolean or a PID. A stale or invalid
  identifier must produce a diagnostic rather than silently disable hooks.
- Suppress only pre-install/post-install automation, not every etckeeper command:
  the outer processing still needs list-installed, unclean, commit and metadata.

Direct user calls to `etckeeper pre-install/post-install` bypass this helper.
If those must participate too, add equivalent coordination in the dispatcher.
Custom hooks that clear the environment or invoke etckeeper directly require
separate consideration. The identifier is coordination, not a security boundary.

## Snapshots and locking

Current pre-install and post-install scripts use fixed files under
`/var/cache/etckeeper/packagelist*`. Parameterize their cache location so the
wrapper can own one initial package snapshot shared by all target repositories.
Legacy invocations can retain the current default. Nested hooks must neither
overwrite nor delete the outer snapshot. Keep final cleanup under the owner;
do not let a successful first repository erase recovery data for another.

A wrapper-only lock excludes another wrapper, but not ordinary pkg/ports hooks
or daily commits. Extend the common helper and periodic path to respect the
same transaction coordination. Avoid holding a lock and having an inherited
hook wait for that same lock: recognized nested hooks must skip immediately.
Nonparticipating package operations cannot be made safe merely by rejecting
their hook; the local pkg code ignores plugin callback return values in the
job path. Document no concurrent package managers unless stronger cooperation
is implemented. A lock also does not exclude arbitrary manual git commands.

The daily script currently deletes package snapshots older than one day.
It must check active transaction ownership instead: long builds can exceed
one day. Stale state after reboot or SIGKILL should require explicit recovery,
not automatic snapshot deletion. Use a kernel-backed lock where practical;
verify FreeBSD lockf descriptor/process lifetime behavior before implementation.

## Failure and interruption policy

| Condition | Proposed result |
| --- | --- |
| Preflight or pre-hook failure | Do not start portmaster; report failure. |
| Portmaster fails; finalization succeeds | Return portmaster's original nonzero status. |
| Portmaster succeeds; finalization fails | Return nonzero etckeeper failure status; retain recovery state. |
| Both fail | Return portmaster status and clearly report finalization failures and recovery location. |
| INT/TERM/HUP | Coordinate termination, wait for modifying processes to stop, then attempt finalization once. |
| SIGKILL, power loss, or surviving writers | Keep state for recovery; do not claim finalization succeeded. |

An EXIT trap alone is insufficient: finalization must never race a still-running
package operation. Preserve foreground terminal behavior for interactive prompts.
Do not naively background portmaster, which can change stdin and signal behavior.
Signal forwarding, descendant termination and repeated interrupts need FreeBSD
integration tests before selecting the exact shell implementation.

Current post-install warns on commit failure but can return success. Make
failure observable in transaction mode, and check repository cleanliness after
finalization. Test errors from the cleanliness query separately from a clean
result. Push failures are currently ignored by commit.d/99push; local commit
completion and remote replication should remain distinct outcomes.

Package enumeration currently invokes dynamic `pkg`, although portmaster uses
pkg-static. For transaction snapshots, prefer the actual static binary where
supported and fail on query errors. Otherwise upgrading pkg or its libraries
can yield an empty or unusable final snapshot. Deleted files also cannot reliably
be attributed using post-deletion `pkg which`; the full package-list difference
is the dependable transaction-level record.

## Proposed implementation scope

- New `pkgng/etckeeper-portmaster` plus install rule and usage documentation.
- Transaction coordination/state helper shared with `pkgng/etckeeper-dirs`.
- Failure aggregation and quoted argument forwarding in `etckeeper-dirs`.
- Configurable snapshot location and observable pre/post failures.
- Periodic transaction awareness and static package query support.
- Preserve existing pkg-delete/register command failures: their current scripts
  return the last post-hook status and use unquoted `$*`. Hook suppression must
  not turn an underlying pkg failure into apparent success.
- No changes to portmaster, pkg-static, or the C plugin are required for the
  principal wrapper path.

## Validation before deployment

Use mock commands for exact argument forwarding, ordering, nested suppression,
all-target finalization, exit status precedence, retained recovery state and
concurrent wrapper exclusion. On FreeBSD, test an actual install, upgrade,
delete-only run, build failure after deletion, recursive portmaster invocation,
interactive prompt, INT/TERM, pkg self-upgrade, periodic overlap, and recovery
after forced termination. Test two repositories with failure in either one.

Relevant inspected files: `pkgng/etckeeper-dirs`, `pkgng/etckeeper.c`,
`pkgng/pkg-register-wrapper`, `pkgng/pkg-delete-wrapper`,
`pre-install.d/10packagelist`, `pre-install.d/50uncommitted-changes`,
`post-install.d/50vcs-commit`, `list-installed.d/50list-installed`, `daily`,
`commit.d/99push`, `Makefile`; sibling `portmaster/portmaster` and
`pkg/libpkg/plugins.c`, `pkg/libpkg/pkg_jobs.c`.
