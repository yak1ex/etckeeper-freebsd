#!/bin/sh
# Run in a FreeBSD terminal; answer with the synthetic text shown below.
set -eu
work=$(mktemp -d /tmp/etckeeper-terminal.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
cc -Wall -Wextra -Werror -o "$work/runner" "${0%/*}/../pkgng/portmaster-run.c"
mkdir "$work/state"
cat > "$work/command" <<'EOF'
#!/bin/sh
set -eu
[ -t 0 ] && [ -t 1 ] && [ -t 2 ]
printf 'Type synthetic reply: '
IFS= read -r reply
[ "$reply" = 'synthetic reply' ]
echo 'Foreground terminal input/output passed'
EOF
chmod +x "$work/command"
"$work/runner" "$work/state" "$work/command"
[ "$(cat "$work/state/writers-stopped")" -eq 0 ]
