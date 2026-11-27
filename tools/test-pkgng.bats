#!/usr/bin/env bats
# Replace installed paths only in private copies; never touch host pkg state.
setup() {
    source_dir="$BATS_TEST_DIRNAME/.."
    work="$BATS_TEST_TMPDIR/work"
    mkdir -p "$work/conf" "$work/cache"
    export ETCKEEPER_CONF_DIR="$work/conf"
    export TRACE="$work/trace" ARGS="$work/args"
    export PRE_STATUS=0 POST_STATUS=0 PKG_STATUS=0
    cat > "$work/hook" <<'EOF'
#!/bin/sh
echo "$1" >> "$TRACE"
case "$1" in
pre-install) exit "$PRE_STATUS" ;;
post-install) exit "$POST_STATUS" ;;
esac
EOF
    cat > "$work/package command" <<'EOF'
#!/bin/sh
echo package >> "$TRACE"
printf '<%s>\n' "$@" > "$ARGS"
exit "$PKG_STATUS"
EOF
    chmod +x "$work/hook" "$work/package command"
    for name in pkg-delete-wrapper pkg-register-wrapper; do
        sed "s|/usr/local/libexec/etckeeper/etckeeper-dirs|$work/hook|g" \
            "$source_dir/pkgng/$name" > "$work/$name"
    done
}

@test "wrappers preserve arguments and command ordering" {
    for kind in delete register; do
        : > "$TRACE"
        run sh "$work/pkg-$kind-wrapper" "$work/package command" 'two words' '' '*'
        [ "$status" -eq 0 ]
        [ "$(cat "$TRACE")" = "$(printf 'pre-install\npackage\npost-install')" ]
        expected="$(printf '<%s>\n' "$kind")"
        if [ "$kind" = delete ]; then expected="$expected
<-y>"; fi
        expected="$expected
<two words>
<>
<*>"
        [ "$(cat "$ARGS")" = "$expected" ]
    done
}

@test "pre-hook failures prevent package and post-hook execution" {
    export PRE_STATUS=23
    for kind in delete register; do
        : > "$TRACE"
        run sh "$work/pkg-$kind-wrapper" "$work/package command"
        [ "$status" -eq 23 ]
        [ "$(cat "$TRACE")" = pre-install ]
    done
}

@test "package failures survive post-hook failures; post-hooks still run" {
    export PKG_STATUS=42 POST_STATUS=24
    for kind in delete register; do
        : > "$TRACE"
        run sh "$work/pkg-$kind-wrapper" "$work/package command"
        [ "$status" -eq 42 ]
        [ "$(tail -n 1 "$TRACE")" = post-install ]
    done
}

@test "successful package commands report post-hook failures" {
    export POST_STATUS=24
    for kind in delete register; do
        run sh "$work/pkg-$kind-wrapper" "$work/package command"
        [ "$status" -eq 24 ]
    done
}

@test "missing package commands retain status 127 and run post-hooks" {
    for kind in delete register; do
        : > "$TRACE"
        if sh "$work/pkg-$kind-wrapper" "$work/missing"; then
            return 1
        else
            [ "$?" -eq 127 ]
        fi
        [ "$(cat "$TRACE")" = "$(printf 'pre-install\npost-install')" ]
    done
}

@test "pkgng commit hooks propagate commit failures and accept clean trees" {
    cat > "$work/etckeeper" <<'EOF'
#!/bin/sh
case "$1" in
unclean) exit "$UNCLEAN_STATUS" ;;
commit) exit "$COMMIT_STATUS" ;;
esac
EOF
    chmod +x "$work/etckeeper"
    export PATH="$work:$PATH" LOWLEVEL_PACKAGE_MANAGER=pkgng
    export VCS=git ETCKEEPER_DIR="$work" HIGHLEVEL_PACKAGE_MANAGER=pkg
    export AVOID_COMMIT_BEFORE_INSTALL=0
    export UNCLEAN_STATUS=0 COMMIT_STATUS=37
    sed "s|/var/cache/etckeeper/packagelist|$work/cache/packagelist|g" \
        "$source_dir/post-install.d/50vcs-commit" > "$work/post"
    for script in "$source_dir/pre-install.d/50uncommitted-changes" "$work/post"; do
        run sh "$script"
        [ "$status" -eq 37 ]
        export COMMIT_STATUS=0
        run sh "$script"
        [ "$status" -eq 0 ]
        export UNCLEAN_STATUS=1 COMMIT_STATUS=37
        run sh "$script"
        [ "$status" -eq 0 ]
        export UNCLEAN_STATUS=0
    done
}

@test "directory hooks stop before installation and retain failed snapshots" {
    echo 'AUTOCOMMIT_DIRS="first second"' > "$work/conf/etckeeper.conf"
    cat > "$work/etckeeper" <<'EOF'
#!/bin/sh
printf '%s\n' "$ETCKEEPER_DIR" >> "$TRACE"
printf '<%s>\n' "$@" > "$ARGS"
[ "$ETCKEEPER_DIR" != first ] || exit 31
EOF
    chmod +x "$work/etckeeper"
    sed -e "s|/usr/local/bin/etckeeper|$work/etckeeper|g" \
        -e "s|/var/cache/etckeeper/packagelist|$work/cache/packagelist|g" \
        "$source_dir/pkgng/etckeeper-dirs" > "$work/dirs"
    run sh "$work/dirs" pre-install 'two words' '' '*'
    [ "$status" -eq 31 ]
    [ "$(cat "$TRACE")" = first ]
    touch "$work/cache/packagelist.pre-install"
    : > "$TRACE"
    run sh "$work/dirs" post-install 'two words' '' '*'
    [ "$status" -eq 31 ]
    [ "$(cat "$TRACE")" = "$(printf 'first\nsecond')" ]
    [ -f "$work/cache/packagelist.pre-install" ]
    [ "$(cat "$ARGS")" = "$(printf '<post-install>\n<two words>\n<>\n<*>')" ]
    echo 'AUTOCOMMIT_DIRS="second"' > "$work/conf/etckeeper.conf"
    run sh "$work/dirs" post-install
    [ "$status" -eq 0 ]
    [ ! -f "$work/cache/packagelist.pre-install" ]
}
