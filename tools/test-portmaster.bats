#!/usr/bin/env bats
# Private copies replace installed paths; no host package state is touched.
setup() {
    source_dir="$BATS_TEST_DIRNAME/.."
    work="$BATS_TEST_TMPDIR/work"
    mkdir -p "$work/conf" "$work/cache" "$work/first" "$work/second"
    export ETCKEEPER_CONF_DIR="$work/conf" ETCKEEPER_CACHE_DIR="$work/cache"
    export TRACE="$work/trace" ARGS="$work/args" WORK="$work"
    export PRE_STATUS=0 POST_STATUS=0 PKG_STATUS=0 QUERY_STATUS=0 QUERY_FINAL_STATUS=0
    unset ETCKEEPER_PORTMASTER_TOKEN
    for dir in first second; do
        git init -q "$work/$dir"
        git -C "$work/$dir" -c user.name=Test -c user.email=test@example.invalid commit --allow-empty -qm initial
    done
    printf 'AUTOCOMMIT_DIRS="%s/first %s/second"\n' "$work" "$work" > "$work/conf/etckeeper.conf"
    cat > "$work/etckeeper" <<'EOF'
#!/bin/sh
printf '%s %s\n' "$1" "${ETCKEEPER_DIR##*/}" >> "$TRACE"
case "$1" in
pre-install) exit "$PRE_STATUS" ;;
post-install) [ "${ETCKEEPER_DIR##*/}" != first ] || exit "$POST_STATUS" ;;
esac
EOF
    cat > "$work/portmaster" <<'EOF'
#!/bin/sh
echo portmaster >> "$TRACE"
printf '<%s>\n' "$@" > "$ARGS"
# Nested dynamic and ports hooks must leave the original snapshot untouched.
sh "$WORK/dirs" pre-install || exit $?
sh "$WORK/dirs" post-install || exit $?
if [ "${INTERRUPT:-0}" = 1 ]; then kill -TERM "$PPID"; fi
if [ "${RECURSE:-0}" = 1 ]; then
    ETCKEEPER_PORTMASTER_TOKEN= sh "$WORK/wrapper" && exit 98
fi
exit "$PKG_STATUS"
EOF
    cat > "$work/pkg-static" <<'EOF'
#!/bin/sh
echo 'synthetic-1.0'
[ ! -f "$ETCKEEPER_PACKAGE_SNAPSHOT.fmt" ] || exit "$QUERY_FINAL_STATUS"
exit "$QUERY_STATUS"
EOF
    chmod +x "$work/etckeeper" "$work/portmaster" "$work/pkg-static"
    cat > "$work/runner" <<'EOF'
#!/bin/sh
state=$1
shift
result=0
"$@" || result=$?
[ "${NO_PROOF:-0}" = 1 ] || printf '%s\n' "$result" > "$state/writers-stopped"
exit "$result"
EOF
    chmod +x "$work/runner"
    sed -e "s|/usr/local/bin/etckeeper|$work/etckeeper|g" \
        -e "s|/usr/local/sbin/portmaster|$work/portmaster|g" \
        -e "s|/usr/local/sbin/pkg-static|$work/pkg-static|g" \
        -e "s|/usr/local/libexec/etckeeper/portmaster-run|$work/runner|g" \
        "$source_dir/pkgng/etckeeper-portmaster" > "$work/wrapper"
    sed "s|/usr/local/bin/etckeeper|$work/etckeeper|g" \
        "$source_dir/pkgng/etckeeper-dirs" > "$work/dirs"
}

@test "whole run forwards arguments, suppresses nested hooks and finalizes both targets" {
    run sh "$work/wrapper" 'two words' '' '*'
    [ "$status" -eq 0 ]
    [ "$(cat "$ARGS")" = "$(printf '<two words>\n<>\n<*>')" ]
    [ "$(cat "$TRACE")" = "$(printf 'pre-install first\npre-install second\nportmaster\npost-install first\npost-install second')" ]
    [ ! -e "$work/cache/portmaster-active" ]
}

@test "preflight failure aborts the command and retains evidence" {
    export PRE_STATUS=23
    run sh "$work/wrapper"
    [ "$status" -ne 0 ]
    [ "$(cat "$TRACE")" = 'pre-install first' ]
    [ -f "$work/cache/portmaster-active/packagelist.pre-install" ]
}

@test "command failure is preserved while both repositories finalize" {
    export PKG_STATUS=42
    run sh "$work/wrapper"
    [ "$status" -eq 42 ]
    [ "$(tail -n 1 "$TRACE")" = 'post-install second' ]
    [ ! -e "$work/cache/portmaster-active" ]
}

@test "finalization failures retain state and continue through both repositories" {
    export POST_STATUS=31
    run sh "$work/wrapper"
    [ "$status" -eq 1 ]
    [ "$(tail -n 1 "$TRACE")" = 'post-install second' ]
    [ "$(cat "$work/cache/portmaster-active/phase")" = failed ]
    export PKG_STATUS=42
    # Explicitly retire this synthetic failure to exercise both-fail precedence.
    rm -rf "$work/cache/portmaster-active"
    run sh "$work/wrapper"
    [ "$status" -eq 42 ]
}

@test "snapshot query failure prevents portmaster execution" {
    export QUERY_STATUS=37
    run sh "$work/wrapper"
    [ "$status" -eq 37 ]
    [ ! -f "$TRACE" ]
    [ -d "$work/cache/portmaster-active" ]
}

@test "final query failure retains state without committing incomplete package data" {
    export QUERY_FINAL_STATUS=37
    run sh "$work/wrapper"
    [ "$status" -eq 1 ]
    [ "$(tail -n 1 "$TRACE")" = portmaster ]
    [ -f "$work/cache/portmaster-active/packagelist.pre-install" ]
    [ ! -f "$work/cache/portmaster-active/packagelist.final" ]
}

@test "daily commit preserves old snapshots while transaction ownership exists" {
    mkdir "$work/cache/portmaster-active"
    touch -t 202001010000 "$work/cache/packagelist.pre-install"
    run sh "$source_dir/daily"
    [ "$status" -eq 0 ]
    [ -f "$work/cache/packagelist.pre-install" ]
    [ ! -f "$TRACE" ]
}

@test "missing supervisor proof retains state even after apparent command success" {
    export NO_PROOF=1
    run sh "$work/wrapper"
    [ "$status" -eq 125 ]
    [ "$(tail -n 1 "$TRACE")" = portmaster ]
    [ -d "$work/cache/portmaster-active" ]
}

@test "durable lock excludes another wrapper and stale tokens fail closed" {
    export RECURSE=1
    run sh "$work/wrapper"
    [ "$status" -eq 0 ]
    [[ "$output" = *'active or unfinished transaction'* ]]
    export ETCKEEPER_PORTMASTER_TOKEN=invalid
    run sh "$work/dirs" pre-install
    [ "$status" -eq 1 ]
    [[ "$output" = *'invalid or stale'* ]]
}

@test "termination retains ownership and does not race finalization" {
    export INTERRUPT=1
    run sh "$work/wrapper"
    [ "$status" -eq 143 ]
    [ "$(cat "$work/cache/portmaster-active/phase")" = interrupted ]
    [ "$(tail -n 1 "$TRACE")" = portmaster ]
    run sh "$work/dirs" post-install
    [ "$status" -eq 1 ]
}

@test "explicit recovery retries finalization without rerunning portmaster" {
    export POST_STATUS=31
    run sh "$work/wrapper"
    [ "$status" -eq 1 ]
    export POST_STATUS=0 ETCKEEPER_PORTMASTER_RECOVER=writers-stopped
    : > "$TRACE"
    run sh "$work/wrapper"
    [ "$status" -eq 0 ]
    [ "$(cat "$TRACE")" = "$(printf 'post-install first\npost-install second')" ]
    [ ! -d "$work/cache/portmaster-active" ]
}

@test "real hooks commit changes once in each Git repository after command failure" {
    cp "$source_dir/etckeeper" "$work/etckeeper"
    cp -R "$source_dir/"*.d "$work/conf/"
    chmod +x "$work/etckeeper"
    export PATH="$work:$PATH" AVOID_SPECIAL_FILE_WARNING=1
    export GIT_AUTHOR_NAME=Test GIT_COMMITTER_NAME=Test
    export GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_EMAIL=test@example.invalid
    printf '\nVCS=git\nLOWLEVEL_PACKAGE_MANAGER=pkgng\nHIGHLEVEL_PACKAGE_MANAGER=pkgng\n' >> "$work/conf/etckeeper.conf"
    for dir in first second; do
        ETCKEEPER_DIR="$work/$dir" "$work/etckeeper" init
        ETCKEEPER_DIR="$work/$dir" "$work/etckeeper" commit initial
    done
    cat > "$work/portmaster" <<'EOF'
#!/bin/sh
sh "$WORK/dirs" pre-install || exit $?
echo changed > "$WORK/first/synthetic.conf"
echo changed > "$WORK/second/synthetic.conf"
sh "$WORK/dirs" post-install || exit $?
exit 42
EOF
    run sh "$work/wrapper"
    [ "$status" -eq 42 ]
    for dir in first second; do
        [ -z "$(git -C "$work/$dir" status --porcelain)" ]
        [ "$(git -C "$work/$dir" log -1 --format=%s)" = "committing changes in $work/$dir after portmaster run (exit 42)" ]
        [ "$(git -C "$work/$dir" rev-list --count HEAD)" -eq 3 ]
    done
    cat > "$work/portmaster" <<'EOF'
#!/bin/sh
chmod 640 "$WORK/first/synthetic.conf" "$WORK/second/synthetic.conf"
EOF
    run sh "$work/wrapper"
    [ "$status" -eq 0 ]
    for dir in first second; do
        [ -z "$(git -C "$work/$dir" status --porcelain)" ]
        [ "$(git -C "$work/$dir" rev-list --count HEAD)" -eq 4 ]
        grep -q "chmod 0640 './synthetic.conf'" "$work/$dir/.etckeeper"
    done
}
