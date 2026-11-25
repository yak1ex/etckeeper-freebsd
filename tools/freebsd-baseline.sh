#!/bin/sh
# Run the existing suite in a disposable FreeBSD guest; retain its evidence.
set -eu

if [ "$(uname -s)" != FreeBSD ]; then
	echo "Run this baseline in a disposable FreeBSD environment." >&2
	exit 1
fi
if [ "$(id -u)" != 0 ]; then
	echo "Run as root in the disposable guest to exercise ownership tests." >&2
	exit 1
fi
for tool in gmake bats git perl; do
	if ! command -v "$tool" >/dev/null 2>&1; then
		echo "Missing existing test prerequisite: $tool" >&2
		exit 1
	fi
done

source_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$source_dir"
umask 077
work_dir=$(mktemp -d -t etckeeper-baseline)
mkdir "$work_dir/home"

{
	printf 'Source revision: %s\n' "${SOURCE_REVISION:-not supplied}"
	printf 'Kernel and userland:\n'
	freebsd-version -ku
	uname -m
	gmake --version | head -n 1
	bats --version
	git --version
	perl -e 'printf "Perl %vd\n", $^V'
	printf 'UID: %s\n' "$(id -u)"
} > "$work_dir/environment.log"
cat "$work_dir/environment.log"

# The suite supplies its own temporary ETCKEEPER_DIR and configuration path.
# Isolate Git configuration and HOME from the guest administrator's settings.
unset GIT_DIR GIT_WORK_TREE
if env HOME="$work_dir/home" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
	TMPDIR="$work_dir" gmake test TESTDIR="$work_dir/repository" \
	> "$work_dir/tests.log" 2>&1; then
	result=0
else
	result=$?
fi
cat "$work_dir/tests.log"
printf '%s\n' "$result" > "$work_dir/exit-status"
printf 'Baseline exit status: %s\nEvidence: %s\n' "$result" "$work_dir"
exit "$result"
