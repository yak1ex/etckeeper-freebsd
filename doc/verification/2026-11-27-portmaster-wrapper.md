# Whole-run wrapper verification, 2026-11-27

Task: T004. Disposable QEMU TCG guest, FreeBSD kernel/userland 15.1-RELEASE
amd64, root. pkg 2.9.2, pkgconf 3.0.7 (package 3.0.7,1), GNU Make 4.4.1,
Bats 1.13.0, Git 2.56.1, Perl 5.42.3, FreeBSD clang 19.1.7.

## Source and isolation

Base revision `fa3e45a54940b5992224d760b9e4e9e80fe7fd19` was transferred
using `git archive`, then overlaid with working-tree scripts, C source,
Makefile and tests. This is a working-tree run. Archive extraction preserved
tracked symlinks and modes. The final live fixture was transferred separately
as it was refined. Host and guest SHA-256 matched:

| File | SHA-256 |
| --- | --- |
| `pkgng/etckeeper-portmaster` | `cdac852f2ddf54f5dcb605f860abfae3ab0975a8360ae220c3b240966f8c8691` |
| `pkgng/portmaster-run.c` | `9cd7fb50bf4e3c330f30fd8026e3b99336fd01ef6b5aa3dc6d086ba7652d6580` |
| `tools/freebsd-portmaster-live.sh` | `4e464c3551f87ae926dd92f82d9d61fb95ef0b5441d0483fffbbb0f87866028c` |

Only the disposable guest received `gmake install` and `cd pkgng && make install`.
This installed the helper, wrapper and hooks, and adjusted guest `/etc/make.conf`.
The existing plugin build requirement pkgconf was provisioned there. Legacy
optional Python integrations were not installed (the install recipe reports
their missing Python interpreter and continues).

The unmodified sibling portmaster source at
`91c50e3030e1a4625376e53f876c92b5d5732cc0` was installed in the guest; its
packaging version placeholder was left unchanged. A sparse disposable FreeBSD
ports checkout at `bd5c39ace26ef763e8dc2b7bfd00fc23039f0b88` supplied Mk,
Templates, Tools and Keywords. A synthetic, distfile-free port writes only two
temporary configuration targets. HOME, etckeeper configuration/cache and pkg
database are private temporary directories. The provisioned pkg manifest is
registered in the private database without installing files; the fixture's
`PKG_DEPENDS` is empty to avoid rebuilding/upgrading the provisioned manager.
Neither sibling reference checkout nor host system configuration was changed.

## Commands and focused results

From the guest source directory:

```sh
bats tools/test-portmaster.bats tools/test-pkgng.bats
sh tools/test-portmaster-run.sh
sh tools/test-pkgng-plugin.sh
cd pkgng && make && make install
```

- All 19 Bats cases passed: 12 wrapper cases and 7 T003 regressions. Coverage
  includes argument boundaries, nested suppression, preflight abort, command
  and finalization status precedence, all-target processing, initial/final
  query errors, durable exclusion, invalid tokens, missing completion proof,
  old snapshot preservation, termination, explicit recovery, real Git commits,
  and permission-only changes through real metadata hooks.
- The native supervisor compiled with `-Wall -Wextra -Werror`. A command exits
  while its orphaned child writes later; the supervisor returns only after
  that write. HUP, INT and TERM each wait for the writer and return 129, 130
  and 143. SIGKILL leaves no completion proof; the test waits for its synthetic
  orphan before cleaning up. Process-title inspection confirms the supervisor
  does not expose the child command path to portmaster's peer cleanup.
- `sh tools/test-portmaster-terminal.sh` ran through an interactive SSH PTY.
  The supervised child confirmed all three terminal descriptors, prompted,
  received `synthetic reply`, and returned success with completion proof.
- The real plugin built/installed against the guest's actual pkg.h/API.
  A dynamic pkg query with the fixture's plugin-enabled configuration also
  completed without loader errors. The API/process stub harness passed its
  six success/EINTR/exit/signal/wait/spawn cases.
- `SOURCE_REVISION=fa3e45a-plus-T004-working-tree sh tools/freebsd-baseline.sh`
  passed 10 tests with one intentional debug skip, exit 0. The runner retained
  its evidence. Changed shell scripts passed `sh -n` on both the host and FreeBSD; the guest
  executed the wrapper, hooks and test scripts. `git diff --check` passed.

## Live portmaster acceptance

```sh
ETCKEEPER_DISPOSABLE_GUEST=yes PORTSDIR=/root/t004-ports \
    sh tools/freebsd-portmaster-live.sh
```

The final fixture exited 0 and checked:

1. Initial install of the synthetic port into both repositories.
2. Two upgrades, deliberately failing the first repository's Git commit and
   then the second's. The other repository still finalized each time. After
   restoring its hook, explicit recovery retried both targets without rerunning
   portmaster or duplicating the successful commit.
3. A failing make install after the old package's direct `pkg-static delete`.
   Portmaster returned 1; the wrapper committed both deletions and returned 1.
4. Reinstallation, then TERM sent to the wrapper during a delayed real make
   install. The command subtree finished, the wrapper returned 143 and retained
   state without final commits. Explicit recovery returned the saved 143 while
   committing both final states and clearing ownership.
5. Delete-only `-e`, including unmodified portmaster's exec/recursion into `-s`.

Both repositories ended clean with exactly eight commits: initial plus one
final commit per seven logical operations. No preliminary commit was needed
because the fixture started each operation clean.

Raw focused, reaper, baseline, installation and live logs were retrieved to
`%LOCALAPPDATA%\etckeeper-freebsd-vm\t004-evidence-2026-11-27\t004-evidence.tar`.
The live fixture and guest sources/state remain outside Git for inspection.

## Findings and limits

The first live attempts refined the fixture (missing pkg-descr, unnecessary
pkg dependency upgrade, and install-stage failure injection). An unwanted pkg
dependency build was stopped in the guest. These attempts are not passing
acceptance runs. The final fixture uses a guarded `.BEGIN` on the requested
`install` target, after portmaster's direct static deletion, to inject failure
or a delayed writer without replacing ports' own installation recipe.

Two product changes followed actual evidence: a shell wrapper alone cannot
assume descendants stopped when portmaster exits; and portmaster's failure
cleanup matches its full executable path in peer argument lists. The native
reaper and its independent process title address those observations.

Another attempt reported `pkg-static: PRE-INSTALL script failed`, followed by
a successful portmaster status. The wrapper preserves that observable status;
it cannot independently infer every hidden nested failure. This is candidate
C002, with no changes to pkg or portmaster. pkg's ignored plugin return values
remain the limitation recorded in T003.

The first wrapper requires root and ordinary Git repositories. It does not
provide rollback, atomic multi-repository commits, or exclusion of arbitrary
administrative writes. Unrelated package operations must not overlap it;
hook rejection cannot force pkg to abort. Interruptions retain state for
explicit recovery, even after the reaper has stopped all writers.

No pkg self-upgrade, forced reboot, production host, alternate VCS wrapper,
or automatic interrupt finalization was tested or claimed. Kernel SIGKILL
behavior was tested with the native supervisor; live package interruption
coverage is listed with the final fixture result.

## User verification pending

The recorded results above are from the disposable FreeBSD guest. The user
has not yet checked behavior on actual running FreeBSD environments. Overall
activity status is Awaiting User Verification; T004 remains in progress until
the user confirms those checks. Record the actual FreeBSD version, operations
checked and results when available.
