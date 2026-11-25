# FreeBSD test environment

Use a disposable FreeBSD guest to test code that changes system configuration
or the pkg database. A local FreeBSD host can provide supplementary manual
verification, but use a dedicated test system and synthetic configuration.

## Observed development host

- Windows 11, QEMU 11.1.0; `qemu-system-x86_64 -accel help` lists `whpx` and
  `tcg`. TCG reached a FreeBSD 15.1-RELEASE root console. WHPX started the
  kernel but did not advance past early boot during the observation, so use
  TCG for this host until WHPX has been investigated.
- Bats was not found on the Windows host. The disposable guest uses the
  existing test prerequisites: `gmake`, `bats-core`, `git`, and `perl5`.
  `test-etckeeper` is a Bats suite; a host syntax check does not substitute
  for running it on FreeBSD.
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
  -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22
```

The overlay depends on the base image: keep the base at the same path and do
not modify it. The QEMU graphical console allows guest setup. TCG is slower
than hardware acceleration. Shutdown the
guest cleanly before copying or discarding an overlay. An overlay makes tests
repeatable but is not a backup or an isolation boundary against hostile code.

The isolated test image allowed root console login without a password and
obtained a user-mode network address. Do not expose that default installation
to an untrusted network. The command above forwards SSH on host loopback only;
it does not configure guest sshd. Use a different port if 2222 is occupied.

## Guest access and prerequisites

Create a dedicated test key outside the repository. On this Windows host use
Windows OpenSSH explicitly to avoid mixing its paths with Cygwin SSH:

```powershell
$vmDir = Join-Path $env:LOCALAPPDATA 'etckeeper-freebsd-vm'
$sshTools = Join-Path $env:WINDIR 'System32/OpenSSH'
& "$sshTools/ssh-keygen.exe" -q -t ed25519 -N '' -f "$vmDir/test-key"
Get-Content "$vmDir/test-key.pub"
```

Generate the key only once; never overwrite an existing key. In the disposable
guest's root console, create `/root/.ssh` with mode 700, put the displayed
public key in `/root/.ssh/authorized_keys` with mode 600, and configure sshd
for key-only root login. A minimal `/etc/ssh/sshd_config` for this test guest is:

```text
PermitRootLogin prohibit-password
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM yes
Subsystem sftp /usr/libexec/sftp-server
```

Start guest SSH with `service sshd onestart`. From PowerShell verify access:

```powershell
& "$sshTools/ssh.exe" -i "$vmDir/test-key" -p 2222 `
  -o BatchMode=yes -o StrictHostKeyChecking=accept-new `
  -o "UserKnownHostsFile=$vmDir/known-hosts" root@127.0.0.1 'freebsd-version -ku'
```

Keep host keys pinned in this separate known-hosts file; a fresh guest has a
new identity, so review a mismatch rather than disabling verification. Then,
inside this disposable guest only, install the existing prerequisites:

```sh
pkg install -y gmake bats-core git perl5
```

The package manager may bootstrap or update itself and fetch repository
catalogues first. This is guest provisioning, not a project dependency change.

## Source and test workflow

1. Provision a clean guest checkout or transfer an archive with the changes
   under test. Verify the transferred revision and include uncommitted files
   deliberately; `git archive` alone omits them. Preserve executable bits and
   symlinks, and account for filenames Windows cannot represent. Avoid copying
   host Git metadata or secrets into the guest.
2. Record `freebsd-version -ku`, `uname -m`, `pkg --version`, the product revision,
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

## Repeatable baseline run

From the repository directory, create a Git archive on the Windows host. This
reads symlinks and modes from Git, avoiding the Windows checkout representation:

```powershell
git archive --format=tar --output="$vmDir/source.tar" HEAD
git rev-parse HEAD
Get-FileHash "$vmDir/source.tar" -Algorithm SHA256
& "$sshTools/scp.exe" -i "$vmDir/test-key" -P 2222 `
  -o "UserKnownHostsFile=$vmDir/known-hosts" "$vmDir/source.tar" root@127.0.0.1:/tmp/source.tar
```

`git archive HEAD` excludes uncommitted changes. Transfer changed files
separately when testing a working tree, preserve their executable modes and
symlink semantics, and record that addition in the result. Do not call it an
exact revision run. In a fresh guest source directory:

```sh
sha256 -q /tmp/source.tar
mkdir -p /root/etckeeper-baseline
tar -xf /tmp/source.tar -C /root/etckeeper-baseline
cd /root/etckeeper-baseline
readlink README.md
SOURCE_REVISION=the-recorded-revision sh tools/freebsd-baseline.sh
```

Confirm the guest archive hash matches the host and `README.md` resolves to
`doc/README.mdwn`. Run as guest root to include ownership tests. The runner
uses a private temporary HOME and repository, records versions and the suite
exit status, prints the Bats output, and retains evidence under
`/tmp/etckeeper-baseline.*`. It never installs etckeeper or registers package
hooks. A failing baseline is useful evidence; record failures before fixing
them in a separate robustness change. Retrieve logs with SCP before discarding
the guest. Shut down with `shutdown -p now` after verification.
