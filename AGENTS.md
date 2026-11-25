# Project instructions

Read this file and `TASKS.md` before working. Keep the task record synchronized
with meaningful changes and preserve unrelated working-tree changes.

## Project and workspace

`etckeeper-freebsd` adapts etckeeper for FreeBSD. The deployment target is
FreeBSD, with POSIX shell, C for the pkg plugin, GNU Make for the root project,
and BSD make for `pkgng`. Git is the default supported VCS; existing support
for other VCSes should not be broken without an explicit decision.

This directory is a Git repository inside a larger workspace. Sibling `pkg` and
`portmaster` checkouts are reference source, not dependencies to modify as part
of ordinary etckeeper changes. Inspect each repository's own Git status before
editing it. Windows/Cygwin may show inaccessible symlinks, colon-containing
paths, or misleading changes; never restore or delete them blindly. In
particular, `README.md` is a tracked symlink to `doc/README.mdwn`.

The main entry point is `etckeeper`; command hooks live in `*.d`, FreeBSD
integration in `pkgng`, and the existing Bats suite in `test-etckeeper`. The
wrapper investigation is `doc/portmaster-wrapper-design.md`. Generated output,
VM disks, credentials and guest configuration do not belong in Git.

## Working policy

- Inspect relevant code, callers, tests and repository state before changes.
  Make small changes and preserve interfaces unless the task specifies otherwise.
- Use stable task IDs and the ordered plan in `TASKS.md`. Classify discovered
  work as current scope, another accepted task, a new task, a candidate, or no
  action. Candidates do not authorize implementation. Never reuse task IDs.
- Do not add, remove or change dependencies without prior user approval.
  Existing requirements can be installed in an isolated test environment.
- Do not commit, rewrite history, push or publish unless explicitly authorized.
- Do not expose secrets, SSH keys, machine names or private configuration in
  test output or project files. Use synthetic configuration in tests.
- Do not run installation or package manipulation against the Windows host or
  a production FreeBSD host. Use a disposable guest or explicit manual checks.
- Automated tests must isolate repository directories and package-manager state;
  they must never write to the host's `/etc`, `/usr/local/etc`, or package DB.
- For OS integration, record actual FreeBSD version and commands, and keep work
  in progress until its relevant guest or host behavior has been verified.
  Report unrun or failing tests accurately.
- Review template updates using `.agentic-template.yml`; merge applicable
  changes rather than replacing project-specific records wholesale.

## Commands and verification

Run commands from this repository on FreeBSD unless otherwise specified.

- Build/install: `gmake install`, followed by `cd pkgng && make && make install`;
  use only in a disposable guest. The install modifies `make.conf`.
- Existing test suite: `gmake test`; inspect its Bats and fakeroot requirements
  and run in an isolated FreeBSD environment. Do not assume it is installed.
- Baseline with retained evidence: `sh tools/freebsd-baseline.sh` as root in
  the disposable FreeBSD guest. It runs the existing suite without installing
  etckeeper; see `doc/verification/2026-11-25-freebsd-baseline.md` for results.
- Focused checks: execute the relevant new test script or Bats test when added.
- Shell syntax: `sh -n <script>` for POSIX shell scripts (not Bats files).
- C plugin build: `cd pkgng && make` with FreeBSD pkg development files present.
- Lint, formatter, type check, package/release checks: no project-wide commands
  currently established. Do not invent passing results.
- Guest setup and transfer: see `doc/freebsd-test-environment.md`.

Run relevant focused checks, then the broader applicable suite where available.
For a fix, provide a regression case where practical. Clearly distinguish a
mock test, a FreeBSD guest test, and a manual test on a real FreeBSD host.

## Task handoff

Allowed task states are `pending`, `in progress`, `blocked`, `completed`, and
`cancelled`. The active task is an execution pointer, and its task entry is
authoritative. Keep the active task, plan, waiting party, and required action
consistent. Record evidence and remaining work; never claim platform behavior
was verified just because code was written. Request user input only when a
concrete decision, permission, or manual verification is actually needed.
