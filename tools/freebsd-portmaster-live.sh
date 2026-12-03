#!/bin/sh
# Run only in the disposable guest after installing etckeeper and portmaster.
set -eu
[ "${ETCKEEPER_DISPOSABLE_GUEST:-}" = yes ] || {
    echo 'requires ETCKEEPER_DISPOSABLE_GUEST=yes' >&2; exit 1;
}
[ "$(id -u)" -eq 0 ] || exit 1
: "${PORTSDIR:?set PORTSDIR to a disposable ports checkout}"
work=$(mktemp -d /tmp/etckeeper-portmaster-live.XXXXXXXX)
echo "Evidence and synthetic targets: $work"
port=$PORTSDIR/misc/etckeeper-probe
[ ! -e "$port" ] || { echo "test port already exists: $port" >&2; exit 1; }
mkdir -p "$port" "$work/conf" "$work/cache" "$work/db" \
    "$work/prefix/etc" "$work/other/etc" "$work/home"
# Register the already provisioned pkg in the private DB so ports do not try
# to bootstrap/build a second package manager. This does not install files.
PKG_DBDIR=/var/db/pkg PKG_ENABLE_PLUGINS=false pkg info -R pkg > "$work/pkg-manifest"
export HOME="$work/home" ETCKEEPER_CONF_DIR="$work/conf"
export ETCKEEPER_CACHE_DIR="$work/cache" PKG_DBDIR="$work/db"
export PKG_CONFIG_FILE="$work/pkg.conf" PORTSDIR
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=Test GIT_COMMITTER_NAME=Test
export GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_EMAIL=test@example.invalid
export BATCH=yes
cat > "$PKG_CONFIG_FILE" <<EOF
PKG_DBDIR: "$work/db";
PKG_CACHEDIR: "$work/pkg-cache";
PKG_ENABLE_PLUGINS: true;
PLUGINS: ["etckeeper"];
EOF
PKG_ENABLE_PLUGINS=false pkg register -M "$work/pkg-manifest"
cp -R /usr/local/etc/etckeeper/*.d "$work/conf/"
cat > "$work/conf/etckeeper.conf" <<EOF
VCS=git
LOWLEVEL_PACKAGE_MANAGER=pkgng
HIGHLEVEL_PACKAGE_MANAGER=portmaster
AUTOCOMMIT_DIRS="$work/prefix/etc $work/other/etc"
AVOID_SPECIAL_FILE_WARNING=1
EOF
for dir in "$work/prefix/etc" "$work/other/etc"; do
    ETCKEEPER_DIR="$dir" etckeeper init
    ETCKEEPER_DIR="$dir" etckeeper commit initial
done
write_port() {
    echo 'Synthetic integration fixture. No real system configuration.' > "$port/pkg-descr"
    cat > "$port/Makefile" <<EOF
PORTNAME=etckeeper-probe
PORTVERSION=$1
CATEGORIES=misc
MASTER_SITES=
DISTFILES=
MAINTAINER=test@example.invalid
COMMENT=Synthetic etckeeper integration fixture
WWW=https://example.invalid/
NO_BUILD=yes
NO_ARCH=yes
# pkg was provisioned and registered above; do not rebuild it as a dependency.
PKG_DEPENDS=
PREFIX=$work/prefix
PLIST_FILES=etc/probe.conf $work/other/etc/probe.conf
do-install:
	\${MKDIR} \${STAGEDIR}\${PREFIX}/etc \${STAGEDIR}$work/other/etc
	printf '%s\\n' '$1' > \${STAGEDIR}\${PREFIX}/etc/probe.conf
	printf '%s\\n' '$1' > \${STAGEDIR}$work/other/etc/probe.conf
.include <bsd.port.mk>
.if make(install)
.BEGIN:
	test ! -f $work/fail-install
	if test -f $work/delay-install; then touch $work/writer-ready; sleep 3; fi
.endif
EOF
}
check_clean() {
    [ ! -d "$work/cache/portmaster-active" ]
    for dir in "$work/prefix/etc" "$work/other/etc"; do
        [ -z "$(git -C "$dir" status --porcelain)" ]
        git -C "$dir" log -1 --format='%s'
    done
}
write_port 1.0
etckeeper-portmaster --no-confirm -D -B misc/etckeeper-probe > "$work/install.log" 2>&1
check_clean
[ "$(cat "$work/prefix/etc/probe.conf")" = 1.0 ]
[ "$(cat "$work/other/etc/probe.conf")" = 1.0 ]
write_port 2.0
# Fail each repository's commit in turn, preserving the other one's progress.
for target in prefix other; do
    if [ "$target" = other ]; then write_port 3.0; fi
    hook=$work/$target/etc/.git/hooks/pre-commit
    cp "$hook" "$work/pre-commit.original"
    printf '#!/bin/sh\nexit 55\n' > "$hook"
    result=0
    etckeeper-portmaster --no-confirm -D -B misc/etckeeper-probe > "$work/upgrade-$target.log" 2>&1 || result=$?
    [ "$result" -eq 1 ]
    [ -d "$work/cache/portmaster-active" ]
    cp "$work/pre-commit.original" "$hook"
    ETCKEEPER_PORTMASTER_RECOVER=writers-stopped etckeeper-portmaster > "$work/recovery-$target.log" 2>&1
    check_clean
done
[ "$(cat "$work/prefix/etc/probe.conf")" = 3.0 ]
[ "$(cat "$work/other/etc/probe.conf")" = 3.0 ]
write_port 4.0
touch "$work/fail-install"
result=0
etckeeper-portmaster --no-confirm -D -B misc/etckeeper-probe > "$work/failure-after-delete.log" 2>&1 || result=$?
[ "$result" -eq 1 ]
check_clean
[ ! -e "$work/prefix/etc/probe.conf" ]
[ ! -e "$work/other/etc/probe.conf" ]
rm "$work/fail-install"
etckeeper-portmaster --no-confirm -D -B misc/etckeeper-probe > "$work/reinstall.log" 2>&1
check_clean
write_port 5.0
touch "$work/delay-install"
etckeeper-portmaster --no-confirm -D -B misc/etckeeper-probe > "$work/interrupted.log" 2>&1 &
wrapper=$!
attempt=0
while [ ! -f "$work/writer-ready" ]; do
    attempt=$((attempt + 1))
    [ "$attempt" -lt 600 ]
    kill -0 "$wrapper"
    sleep 0.1
done
kill -TERM "$wrapper"
result=0
wait "$wrapper" || result=$?
[ "$result" -eq 143 ]
[ -d "$work/cache/portmaster-active" ]
for dir in "$work/prefix/etc" "$work/other/etc"; do
    [ "$(git -C "$dir" rev-list --count HEAD)" -eq 6 ]
done
result=0
ETCKEEPER_PORTMASTER_RECOVER=writers-stopped etckeeper-portmaster > "$work/recovery-interrupt.log" 2>&1 || result=$?
[ "$result" -eq 143 ]
check_clean
[ "$(cat "$work/prefix/etc/probe.conf")" = 5.0 ]
[ "$(cat "$work/other/etc/probe.conf")" = 5.0 ]
rm "$work/delay-install"
etckeeper-portmaster --no-confirm -D -B -e etckeeper-probe > "$work/delete.log" 2>&1
check_clean
[ ! -e "$work/prefix/etc/probe.conf" ]
[ ! -e "$work/other/etc/probe.conf" ]
for dir in "$work/prefix/etc" "$work/other/etc"; do
    [ "$(git -C "$dir" rev-list --count HEAD)" -eq 8 ]
done
echo 'Live portmaster: install, upgrades, both-repository recovery, failure after delete, TERM recovery, deletion and recursion passed'
echo "Retained fixture: $port; evidence: $work"
