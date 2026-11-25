# FreeBSD baseline, 2026-11-25

Task: T002. This establishes an executable baseline; it does not claim a passing
suite or validate the proposed portmaster wrapper.

## Environment and source

- FreeBSD kernel and userland: 15.1-RELEASE, amd64.
- QEMU 11.1.0 on Windows, TCG accelerator, 2 virtual CPUs, 2048 MiB memory,
  virtio disk and network, disposable QCOW2 overlay.
- GNU Make 4.4.1, Bats 1.13.0, Git 2.56.1, Perl 5.42.3, pkg 2.9.2.
- Ran as guest root; fakeroot was not installed. Git configuration and HOME
  were isolated by the new baseline runner.
- Product source: `18ee04b180e7ffe31438b9fd12417b45dfb56210` from `dev`,
  transferred with `git archive HEAD`. The uncommitted
  `tools/freebsd-baseline.sh` runner was copied separately; product files and
  existing test cases were not changed for this run.
- Host and guest archive SHA-256 matched:
  `3cc2a90fc7010b39f0b5f036a43f3befd1c19a4b606fc5a1060a863ea299f790`.
- Host and guest runner SHA-256 matched:
  `a3d04fd1f3273fbd5f392112d182781f7b57d37d84c0b7e52a111dcb1e343a58`.
- The transferred README remained a symlink to `doc/README.mdwn`.

## Execution and result

From the extracted source directory in the guest:

```sh
SOURCE_REVISION=18ee04b180e7ffe31438b9fd12417b45dfb56210 sh tools/freebsd-baseline.sh
```

The runner invoked `gmake test` with an explicit private test directory and
retained environment, test output and exit status. Bats reported 11 cases:

- 9 passed, including init, commits, empty-directory metadata, modes, ownership
  by bin:daemon, filenames with spaces, and uninit.
- 1 failed: `root_test: create file owned by root:root`.
- 1 intentionally skipped: `test: etckeeper debug (git)`.

The failure was at `test-etckeeper:75`:

```text
install: unknown group root
```

The fixture assumes a group named `root`. FreeBSD's root user's default group
is `wheel`. This failure needs a portable fixture in T003; do not mask it by
adding a synthetic system group just to make the suite pass.

`gmake test` and the baseline runner returned status 2. The runner passed
`sh -n` in FreeBSD. Etckeeper was not installed in the guest; the test exercised
the source-tree commands against a temporary repository.

Raw `environment.log`, `tests.log` and `exit-status` were copied to the host at
`%LOCALAPPDATA%\etckeeper-freebsd-vm\baseline-evidence-2026-11-25`.
The provisioned guest disk is `baseline-overlay.qcow2` in the same VM directory.
Private keys, host keys, VM disks and machine-local bootstrap helpers remain
outside Git. The guest was shut down after evidence collection.

## Limits and follow-up

This run does not verify the pkg plugin, package lifecycle hooks, periodic
behavior, interruption/recovery, or the future portmaster wrapper. These need
focused tests and FreeBSD integration evidence in subsequent tasks. The suite
also exercises the Perl metadata implementation; the no-Perl fallback remains
unverified. Provisioning uses live package repositories; recorded versions are
the baseline, not a claim of a permanently pinned dependency environment.
