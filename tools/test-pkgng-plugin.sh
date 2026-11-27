#!/bin/sh
# Compile the real plugin against a minimal pkg API stub. No hooks are installed.
set -eu
source_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
cat > "$work/pkg.h" <<'EOF'
#include <sys/cdefs.h>
struct pkg_plugin { int unused; };
struct pkgdb;
enum { EPKG_OK, EPKG_FATAL, PKG_PLUGIN_NAME, PKG_PLUGIN_DESC,
    PKG_PLUGIN_VERSION, PKG_PLUGIN_HOOK_PRE_INSTALL,
    PKG_PLUGIN_HOOK_POST_INSTALL, PKG_PLUGIN_HOOK_PRE_DEINSTALL,
    PKG_PLUGIN_HOOK_POST_DEINSTALL, PKG_PLUGIN_HOOK_PRE_UPGRADE,
    PKG_PLUGIN_HOOK_POST_UPGRADE };
void pkg_plugin_set(struct pkg_plugin *, int, const char *);
int pkg_plugin_hook_register(struct pkg_plugin *, int,
    int (*)(void *, struct pkgdb *));
void pkg_plugin_error(struct pkg_plugin *, const char *, ...);
void pkg_plugin_errno(struct pkg_plugin *, const char *, const char *);
EOF
cat > "$work/test.c" <<'EOF'
#include <assert.h>
#include <signal.h>
#include <stdarg.h>
#include <string.h>
#define posix_spawn test_spawn
#define waitpid test_wait
#include "etckeeper.c"

static int spawn_error, wait_error, interrupted, child_status, diagnostics;
void pkg_plugin_set(struct pkg_plugin *p, int key, const char *value) {}
int pkg_plugin_hook_register(struct pkg_plugin *p, int key,
    int (*hook)(void *, struct pkgdb *)) { return EPKG_OK; }
void pkg_plugin_error(struct pkg_plugin *p, const char *fmt, ...) {
    diagnostics++;
}
void pkg_plugin_errno(struct pkg_plugin *p, const char *msg, const char *arg) {
    diagnostics++;
}
int test_spawn(pid_t *pid, const char *path,
    const posix_spawn_file_actions_t *actions,
    const posix_spawnattr_t *attr, char *const argv[], char *const env[]) {
    assert(strcmp(argv[1], "pre-install") == 0);
    *pid = 123;
    return spawn_error;
}
pid_t test_wait(pid_t pid, int *status, int flags) {
    assert(pid == 123);
    if (interrupted) { interrupted = 0; errno = EINTR; return -1; }
    if (wait_error) { errno = wait_error; return -1; }
    *status = child_status;
    return pid;
}
int main(void) {
    assert(call_etckeeper("pre-install") == EPKG_OK);
    interrupted = 1;
    assert(call_etckeeper("pre-install") == EPKG_OK);
    child_status = 42 << 8;
    assert(call_etckeeper("pre-install") == EPKG_FATAL);
    child_status = SIGTERM;
    assert(call_etckeeper("pre-install") == EPKG_FATAL);
    child_status = 0;
    wait_error = ECHILD;
    assert(call_etckeeper("pre-install") == EPKG_FATAL);
    wait_error = 0;
    spawn_error = ENOENT;
    assert(call_etckeeper("pre-install") == EPKG_FATAL);
    assert(diagnostics == 4);
    puts("plugin: success, EINTR, exit failure, signal, wait and spawn errors passed");
    return 0;
}
EOF
cp "$source_dir/pkgng/etckeeper.c" "$work/etckeeper.c"
cc -Wall -Wextra -Wno-unused-parameter -I "$work" "$work/test.c" -o "$work/test"
"$work/test"
