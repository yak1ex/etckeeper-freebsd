# Tasks

## Project objective

Make the FreeBSD etckeeper integration reliable and testable, then capture a
whole portmaster run as one logical etckeeper transaction without modifying
portmaster itself.

## Scope and current status

The product is `etckeeper-freebsd`; sibling `pkg` and `portmaster` checkouts are
references. FreeBSD is the target; Windows/Cygwin is the current development
host. The wrapper is a design, not an implemented feature. The two README
limitations are hardlinks and portmaster's static pkg deletion path. Work should
first establish a reproducible, isolated FreeBSD verification baseline and
address failure handling needed for reliable integration.

## Current plan

1. `T002` — establish and document an isolated FreeBSD test baseline.
2. `T003` — establish failure-handling and regression-test robustness.
3. `T004` — implement and verify a whole-run portmaster wrapper.

- Selection basis: Obtain reliable platform evidence before changing package
  lifecycle behavior; fix prerequisite error handling before integration.
- Last reviewed: 2026-11-18.

## Active work

- Task: `T002`
- Current step: Provision the disposable guest, transfer sources and run a
  meaningful existing or focused test.
- Waiting on: `agent`
- Required action: Complete and verify the guest baseline where possible.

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

- Status: in progress
- Objective: Provide a repeatable, isolated development and verification setup.
- Scope: Assess host QEMU, provide guest and manual-host guidance, establish the
  existing test suite's prerequisites and record actual platform results.
- Acceptance criteria: A disposable FreeBSD environment boots, sources can be
  transferred safely, and at least one meaningful existing or focused test runs
  with results recorded; manual-host fallback is documented.
- Implemented: QEMU assessed; verified FreeBSD image and overlays created
  outside Git; guest procedure documented in `doc/freebsd-test-environment.md`.
- Verification: QEMU 11.1.0 reports TCG and WHPX accelerators on this host.
  Official FreeBSD 15.1 amd64 UFS QCOW2 archive SHA-256 verified against the
  release checksum; `qemu-img check` found no errors. TCG booted FreeBSD
  15.1-RELEASE to a root console; WHPX remained at early kernel boot during
  this check. Host Bats was not found. Six relevant shell scripts passed
  `sh -n` under Cygwin; this is not a FreeBSD behavior test.
- Remaining: Guest provisioning, source transfer and test execution.

### T003 — Establish integration robustness

- Status: pending
- Objective: Make package hook failure behavior observable and prevent loss of
  command arguments or package-command exit status, with regression coverage.
- Scope: Investigate and fix concrete prerequisite failures in the FreeBSD
  hooks and wrappers without introducing the portmaster transaction yet.
- Acceptance criteria: Focused regression tests cover success and failures;
  relevant existing behavior is verified in FreeBSD and documented.
- Implemented: None.
- Verification: Source inspection only; no fix or regression test yet.
- Remaining: Baseline and implement narrowly scoped fixes after T002.

### T004 — Capture whole portmaster runs

- Status: pending
- Objective: Add `etckeeper-portmaster` with one logical transaction per run.
- Scope: Nested hook coordination, snapshot ownership, failure and recovery
  behavior, installation and documentation, based on the design investigation.
- Acceptance criteria: Unmodified portmaster's delete/install paths are captured
  in both configured repositories; failure and interruption paths are verified
  on FreeBSD; no claim of atomic multi-repository rollback is made.
- Implemented: Design only, in `doc/portmaster-wrapper-design.md`.
- Verification: Local source inspection only; not implemented or runtime tested.
- Remaining: Refine and implement after baseline and robustness work.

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
