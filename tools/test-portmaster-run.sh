#!/bin/sh
# Real FreeBSD kernel reaper test, with synthetic orphaned writers.
set -eu
work=$(mktemp -d /tmp/etckeeper-reaper.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
cc -Wall -Wextra -Werror -o "$work/runner" "${0%/*}/../pkgng/portmaster-run.c"
mkdir "$work/state"
cat > "$work/command" <<'EOF'
#!/bin/sh
(sleep 1; echo stopped > "$1/writer") >/dev/null 2>&1 &
exit 42
EOF
chmod +x "$work/command"
result=0
"$work/runner" "$work/state" "$work/command" "$work" || result=$?
[ "$result" -eq 42 ]
[ "$(cat "$work/writer")" = stopped ]
[ "$(cat "$work/state/writers-stopped")" -eq 42 ]
echo 'FreeBSD process reaper: orphaned writer finished before command status returned'
for sig in HUP INT TERM; do
    mkdir "$work/$sig" "$work/$sig-state"
    "$work/runner" "$work/$sig-state" "$work/command" "$work/$sig" &
    supervisor=$!
    while [ ! -f "$work/$sig-state/supervisor-pid" ]; do sleep 0.05; done
    case "$(ps -p "$supervisor" -o command=)" in
        *"$work/command"*) echo 'supervisor exposes child path to portmaster cleanup' >&2; exit 1 ;;
    esac
    kill -"$sig" "$supervisor"
    result=0
    wait "$supervisor" || result=$?
    case "$sig" in HUP) expected=129 ;; INT) expected=130 ;; TERM) expected=143 ;; esac
    [ "$result" -eq "$expected" ]
    [ "$(cat "$work/$sig/writer")" = stopped ]
    [ "$(cat "$work/$sig-state/writers-stopped")" -eq "$expected" ]
    echo "FreeBSD process reaper: $sig waits for writers and reports interruption"
done
mkdir "$work/killed" "$work/killed-state"
cat > "$work/kill-command" <<'EOF'
#!/bin/sh
(sleep 1; echo stopped > "$1/writer") >/dev/null 2>&1 &
echo ready > "$1/ready"
exit 0
EOF
chmod +x "$work/kill-command"
"$work/runner" "$work/killed-state" "$work/kill-command" "$work/killed" &
supervisor=$!
while [ ! -f "$work/killed/ready" ]; do sleep 0.05; done
kill -KILL "$supervisor"
result=0
wait "$supervisor" || result=$?
[ "$result" -eq 137 ]
[ ! -e "$work/killed-state/writers-stopped" ]
# Let the deliberately orphaned synthetic writer stop before test cleanup.
attempt=0
while [ ! -f "$work/killed/writer" ]; do
    attempt=$((attempt + 1))
    [ "$attempt" -lt 100 ]
    sleep 0.05
done
echo 'FreeBSD process reaper: SIGKILL leaves no completion proof'
