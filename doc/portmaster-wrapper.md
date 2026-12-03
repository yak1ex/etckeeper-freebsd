# Whole-run portmaster wrapper

Install the root project with `gmake install` and build/install the pkg plugin
from `pkgng` as usual. The pkgng install now includes
`/usr/local/sbin/etckeeper-portmaster`. Invoke it as root in place of portmaster:

```sh
etckeeper-portmaster -a
```

Every argument is passed unchanged to `/usr/local/sbin/portmaster`, which is
kept in the foreground through the native `portmaster-run` supervisor for
terminal input/output. The supervisor requires FreeBSD process-reaper support
and is built by `gmake build` or `gmake install` with the system C compiler. Its own recursion remains
unmodified. Even help and dry-run options perform etckeeper preflight and can
commit existing changes. This first implementation requires initialized Git
repositories with a first commit in every `AUTOCOMMIT_DIRS` entry. The existing
space-separated configuration format cannot represent paths containing spaces.
Other VCSes continue to work through the ordinary hooks.

The wrapper captures the initial package list with `pkg-static query`, runs
pre-install handling in every repository, and requires clean Git status before
starting portmaster. Nested pkg/ports pre/post hooks recognize the inherited
transaction token and return without replacing the snapshot or committing.
After the command and all its descendants have exited, the wrapper captures a checked final static
package list and runs post-install in every target, including after a failed
portmaster command. Changed repositories receive a final commit with the full
package difference and command exit status. An unchanged repository needs no
final commit. There is no atomic multi-repository commit or rollback.

Portmaster's nonzero exit status takes precedence over finalization failure.
If portmaster succeeds and finalization fails, the wrapper returns 1. State
is deleted only after successful finalization of every repository.
The wrapper cannot detect failures hidden by portmaster or pkg themselves:
the live fixture observed a package pre-install script diagnostic followed by
a successful portmaster status. Package-script diagnostics still need review.

## Ownership and interruption

`/var/cache/etckeeper/portmaster-active` is a durable lock and root-only state
directory. `ETCKEEPER_CACHE_DIR` in etckeeper.conf can select a different parent.
It contains frozen targets, NUL-separated arguments (never evaluated as shell),
initial/final package snapshots, phase, owner PID, command status when known,
and successfully finalized targets. Another wrapper refuses existing state;
periodic autocommit skips it regardless of age. Ordinary shared hooks reject
unrelated operations while it exists. A stale inherited token is an error.

Do not run other package managers or manual repository commits concurrently.
The lock coordinates wrappers and hooks; pkg ignores plugin callback failures,
and an unrelated operation may therefore proceed despite a hook rejection.
There is also a race with an ordinary operation or daily commit already running
when the wrapper starts. Arbitrary filesystem writes can enter the final commit.
Custom scripts invoking etckeeper directly bypass the shared hook coordinator.

HUP, INT and TERM retain state and return 129, 130 and 143 respectively. The
shell may defer its trap until the supervisor returns. The supervisor acquires
a kernel process reaper, waits for orphaned descendants too, and records proof
that all writers stopped. Its displayed process title avoids portmaster's
path-based peer cleanup. Missing completion proof prevents finalization. A
supervisor receiving HUP, INT or TERM keeps waiting and reports interruption.
A signal sent only to the wrapper PID is not forwarded. No automatic
finalization occurs on interruption; retained state is inspected and recovered
explicitly. Terminal interrupts
normally reach the foreground process group. SIGKILL or a reboot also leaves
state for explicit recovery. Automatic interrupt finalization is deferred
until descendant lifetime handling has been verified with real port builds.
Command statuses of 128 or greater are conservatively treated as interruption
and retain state, even if the command explicitly returned that status.

## Explicit recovery

First ensure portmaster, its recursive processes, make and package writers have
all stopped. Inspect retained targets, phase, snapshots and repository status;
repair the cause of any commit failure. Preserve evidence outside Git if needed.
Then, as root, explicitly acknowledge that writers have stopped:

```sh
env ETCKEEPER_PORTMASTER_RECOVER=writers-stopped etckeeper-portmaster
```

Recovery refuses a live owner or supervisor PID, takes an additional exclusive recovery lock,
uses the recorded targets, captures a new final snapshot, and retries all
repositories. It never reruns portmaster or the pre-hooks. It preserves the
recorded command status (125 if unknown), so successful recovery can return a
nonzero status even when it removes the state. Check the diagnostic and whether
the state remains. Retrying already clean repositories produces no commit.

An interrupted recovery can leave `recovery-lock`; inspect and remove that empty
subdirectory only after ensuring no recovery or writer is running. Incomplete
initial snapshots cannot be recovered automatically. Inspect and manually
commit affected repositories as appropriate, archive the state directory, and
move it out of the active location only after all writers have stopped. Never
blindly remove active state or replace the original snapshot with a new one.

See `TASKS.md` and its linked verification report for tested behavior and limits.
