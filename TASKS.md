# Tasks

## Project objective

Make the FreeBSD etckeeper integration reliable and testable, then capture a
whole portmaster run as one logical etckeeper transaction without modifying
portmaster itself.

## Scope and current status

The product is `etckeeper-freebsd`; sibling `pkg` and `portmaster` checkouts are
references. FreeBSD is the target; Windows/Cygwin is the current development
host. T003 established the robustness baseline. T004 implements and verifies
whole-run portmaster coordination, native descendant supervision and explicit
recovery. FreeBSD focused, baseline, native, terminal and live lifecycle checks
passed in the disposable guest. Awaiting user verification on actual running
FreeBSD environments before completion. Hardlink preservation and hidden nested
package-script failures remain candidates.

## Current plan

1. `T004` - Awaiting user verification on actual running FreeBSD environments.
   Implementation and disposable-guest checks are ready; candidates await triage.

- Selection basis: Obtain reliable platform evidence before changing package
  lifecycle behavior; fix prerequisite error handling before integration.
- Last reviewed: 2026-12-03.

## Active work

- Task: `T004`
- Current step: Awaiting user verification; implementation and guest evidence recorded.
- Waiting on: `User`
- Required action: Check behavior on actual running FreeBSD environments and
  report results, including the FreeBSD version and relevant operations.

## Tasks

### T001 — Set up project records

- Status: completed
- Objective: Adopt the project's agent instructions, plan and provenance from
  the referenced template, adapted to this repository.
- Acceptance criteria: The records identify project scope, verification policy,
  stable task IDs, ordered work and exact template source revision.
- Implemented: Added `AGENTS.md`, `TASKS.md` and `.agentic-template.yml`.
- Verification: Reviewed against the local template checkout and project files.
- Remaining: None.

### T002 — Establish FreeBSD testing

- Status: completed
- Objective: Provide a repeatable, isolated development and verification setup.
- Scope: Assess host QEMU, provide guest and manual-host guidance, establish the
  existing test suite's prerequisites and record actual platform results.
- Acceptance criteria: A disposable FreeBSD environment boots, sources can be
  transferred safely, and at least one meaningful existing or focused test runs
  with results recorded; manual-host fallback is documented.
- Implemented: QEMU guest provisioned with existing test prerequisites and
  loopback-only SSH; source archive and runner transferred with matching
  hashes. Added `tools/freebsd-baseline.sh`, updated guest setup instructions,
  and recorded evidence in `doc/verification/2026-11-25-freebsd-baseline.md`.
- Verification: QEMU 11.1.0 reports TCG and WHPX accelerators on this host.
  Official FreeBSD 15.1 amd64 UFS QCOW2 archive SHA-256 verified against the
  release checksum; `qemu-img check` found no errors. TCG booted FreeBSD
  15.1-RELEASE to a root console; WHPX remained at early kernel boot during
  this check. Host Bats was not found. Six relevant shell scripts passed
  `sh -n` under Cygwin. On 2026-11-25, the existing suite ran on FreeBSD as
  root: 9 passed, 1 failed (`install: unknown group root`), 1 debug test skipped.
  Runner shell syntax passed on FreeBSD, and logs were retrieved to the host.
- Remaining: None for baseline establishment. Fix the known portability failure
  and implement focused hook robustness coverage under T003.

### T003 — Establish integration robustness

- Status: completed
- Objective: Make package hook failure behavior observable and prevent loss of
  command arguments or package-command exit status, with regression coverage.
- Scope: Investigate and fix concrete prerequisite failures in the FreeBSD
  hooks and wrappers without introducing the portmaster transaction yet.
  First correct the nonportable ownership fixture identified by T002.
- Acceptance criteria: Focused regression tests cover success and failures;
  relevant existing behavior is verified in FreeBSD and documented.
- Implemented: Portable root ownership fixture; quoted wrapper arguments;
  pre-hook fail-fast behavior; package exit status preservation; directory
  failure propagation and snapshot retention; plugin signal/wait diagnostics.
  Added pkgng commit-failure propagation, isolated Bats regressions and a C
  plugin API-stub harness. Other package managers retain legacy behavior.
- Verification: FreeBSD 15.1-RELEASE: all 7 focused tests passed; existing suite
  10 passed, 1 debug skip; plugin harness passed six process-result cases.
  Shell syntax and diff checks passed. Native plugin build could not run to
  completion because the guest lacks pkgconf and pkg.h. Details and limits:
  `doc/verification/2026-11-26-integration-robustness.md`.
- Remaining: None within the focused robustness scope. Native plugin build and
  live package lifecycle verification carry forward to T004; pkg's reference
  implementation ignores plugin callback return values, so only the wrappers
  guarantee pre-hook abort.

### T004 — Capture whole portmaster runs

- Status: in progress
- Objective: Add `etckeeper-portmaster` with one logical transaction per run.
- Scope: Nested hook coordination, snapshot ownership, failure and recovery
  behavior, installation and documentation, based on the design investigation.
  Provision the existing native plugin build requirements and verify the plugin
  against the actual pkg API before live package lifecycle testing.
- Acceptance criteria: Unmodified portmaster's delete/install paths are captured
  in both configured repositories; failure and interruption paths are verified
  on FreeBSD; no claim of atomic multi-repository rollback is made.
- Implemented: Root-only Git wrapper, shared static snapshots, nested hook
  suppression, checked cleanliness/metadata, durable ownership, periodic
  exclusion, all-target finalization, exit-status precedence, native FreeBSD
  descendant reaper and explicit recovery. Added installation, usage guidance,
  focused Bats/native/terminal tests and a disposable live ports fixture.
- Verification: FreeBSD 15.1-RELEASE: 19 focused tests passed; native reaper
  orphan/HUP/INT/TERM/SIGKILL checks passed; interactive terminal passed.
  Native pkg plugin build/install, plugin-enabled query and API stub harness
  passed. Existing suite: 10 passed, one debug skip. Live unmodified portmaster
  install/upgrades/delete/recursion, commit failure in either repository and
  explicit recovery, install failure after deletion, and TERM during install
  with recovery all passed. Both repositories finished clean with eight commits
  each (initial plus seven operation commits). Shell syntax and diff checks
  passed. Evidence and limits:
  `doc/verification/2026-11-27-portmaster-wrapper.md`.
- User verification: Awaiting User Verification. The user has not yet checked
  behavior on actual running FreeBSD environments. Disposable-guest results
  do not establish that user verification is complete.
- Remaining: User verification of installation, package lifecycle behavior,
  interruptions and recovery in the intended running FreeBSD environments.
  Root/Git-only initial
  interface; interruptions require explicit recovery; no rollback or atomic
  cross-repository commit. pkg self-upgrade, forced reboot and production-host
  tests were not run. No changes to sibling reference repositories.

## Decisions

### D001 — Use a whole-run portmaster wrapper

- Date: 2026-11-17
- Status: accepted
- Decision: Use a separately named `etckeeper-portmaster` command that brackets
  one portmaster invocation; do not modify portmaster itself.
- Rationale: Its direct `pkg-static delete` bypasses plugin hooks.
- Consequences: Nested hooks, snapshots, failure and concurrency must be
  coordinated. A logical transaction does not imply atomic rollback.
- Related tasks: `T003`, `T004`.

### D002 — Prefer isolated FreeBSD testing

- Date: 2026-11-18
- Status: accepted
- Decision: Use a disposable QEMU FreeBSD guest for repeatable destructive
  integration testing; retain manual transfer to a suitable FreeBSD host as
  a fallback and supplementary real-platform check.
- Rationale: Integration changes can affect `/etc` and the package database.
- Consequences: Do not treat host-only shell checks as FreeBSD validation.
- Related tasks: `T002`, `T003`, `T004`.

## Blocked items

- None.

## Cancelled items

- None.

## Candidate items

### C001 — Preserve hardlink relationships

- Origin: The hardlink limitation in `doc/README.mdwn`.
- Question: Should metadata record and restore hardlink relationships, or is a
  narrower warning policy sufficient?
- Possible relationship: Separate work after the testing and wrapper baseline.
- Disposition: Awaiting triage; not an implementation commitment.

### C002 ? Investigate hidden package-script failures

- Origin: T004 live fixture: pkg reported a failed package pre-install script,
  while the unmodified portmaster run returned success.
- Question: Should independent package-script failure detection be added, or
  should upstream pkg/portmaster behavior be addressed separately?
- Disposition: Candidate only. T004 preserves the observable portmaster status
  and documents this limit; no changes to either reference checkout are authorized.
