# FreeBSD test environment

Use a disposable FreeBSD guest to test code that changes system configuration
or the pkg database. A local FreeBSD host can provide supplementary manual
verification, but use a dedicated test system and synthetic configuration.

## Observed development host

- Windows 11, QEMU 11.1.0; `qemu-system-x86_64 -accel help` lists `whpx` and
  `tcg`. TCG reached a FreeBSD 15.1-RELEASE root console. WHPX started the
  kernel but did not advance past early boot during the observation, so use
  TCG for this host until WHPX has been investigated.
- Bats was not found on the host. `test-etckeeper` is a Bats suite; a host
  syntax check does not substitute for running it on FreeBSD.
- The official FreeBSD 15.1-RELEASE amd64 UFS QCOW2 archive was downloaded to
  `%LOCALAPPDATA%\etckeeper-freebsd-vm` and its SHA-256 checked against the
  official checksum; `qemu-img check` reported no errors. The image and
  experimental overlays are outside Git.
- The image has a 6.03 GiB virtual disk. A separate, larger guest disk or a
  correctly expanded filesystem may be necessary for a ports tree and builds.

Official image and checksum directory:
<https://download.freebsd.org/releases/VM-IMAGES/15.1-RELEASE/amd64/Latest/>.
Check the checksum for any newly downloaded image before using it. The
[FreeBSD handbook](https://docs.freebsd.org/en/books/handbook/bsdinstall/)
distinguishes preinstalled VM images from installation images.

## Starting a disposable guest on Windows

The following commands assume the verified and uncompressed base image is at
the path shown. Use a new overlay name for a new experiment; do not overwrite
an existing overlay with valuable work. Run these in PowerShell:

```powershell
$vmDir = Join-Path $env:LOCALAPPDATA 'etckeeper-freebsd-vm'
$base = Join-Path $vmDir 'FreeBSD-15.1-RELEASE-amd64-ufs.qcow2'
$overlay = Join-Path $vmDir 'development.qcow2'
qemu-img create -f qcow2 -F qcow2 -b "$base" "$overlay"
qemu-system-x86_64 -machine pc,accel=tcg -m 2048 -smp 2 `
  -drive "file=$overlay,if=virtio,format=qcow2" `
  -nic user,model=virtio-net-pci
```

The overlay depends on the base image: keep the base at the same path and do
not modify it. The QEMU graphical console allows guest setup. TCG is slower
than hardware acceleration. Shutdown the
guest cleanly before copying or discarding an overlay. An overlay makes tests
repeatable but is not a backup or an isolation boundary against hostile code.

The isolated test image allowed root console login without a password and
obtained a user-mode network address. Do not expose that default installation
to an untrusted network. The full test workflow has not yet been established.
Set up a guest account and SSH access through the guest's
console according to FreeBSD's instructions. Do not expose the guest SSH port
on the LAN or store a private key in the repository. If SSH is needed, configure
QEMU user-mode port forwarding bound to loopback, such as
`-nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22`; verify port
availability and guest sshd configuration. Forwarding does not configure sshd.

## Source and test workflow

1. Provision a clean guest checkout or transfer an archive with the changes
   under test. Verify the transferred revision and include uncommitted files
   deliberately; `git archive` alone omits them. Preserve executable bits and
   symlinks, and account for filenames Windows cannot represent. Avoid copying
   host Git metadata or secrets into the guest.
2. Record `freebsd-version -ku`, `uname -a`, `pkg --version`, the product revision,
   and installed tool versions. Install the existing test prerequisites in the
   guest: GNU make, Bats, Git, and the tools needed by the test or plugin.
   The FreeBSD pkg plugin build additionally needs a working pkg development
   environment and BSD make. Confirm exact packages and versions there.
3. Inspect `Makefile` and `test-etckeeper` before running `gmake test`. The test
   target creates a temporary directory and can use fakeroot if available;
   inspect its results and skips rather than assuming root tests ran. Run all
   install, plugin and package lifecycle tests only inside the disposable guest.
4. For wrapper work, test both target repositories with synthetic files and
   a disposable package. Cover failures and interruptions as well as success.
   Preserve a clean overlay as a starting point for repeated scenarios.
5. Record commands, versions, results and skips in `TASKS.md`. Avoid recording
   real network addresses, usernames, private keys or host configuration.

For manual validation, transfer the same reviewed source to a dedicated
FreeBSD test host and use the same evidence and isolation rules. Do not run
package manipulation or `gmake install` against a production machine.
