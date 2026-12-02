#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# The gate: each check that a change must pass before its merge.
# Template of the backroom skill. Copy it to tools/gate.sh in the
# project and change the list of checks in checks() below.
#
#   sh tools/gate.sh [--logs DIR] [--list] [--only A,B] [--skip A,B] [--stop]
#
#   --logs DIR   the folder of the logs (default: gate-logs)
#   --list       print the name and the command of each check, and stop
#   --only A,B   run only these checks
#   --skip A,B   do not run these checks (each one counts as a skip)
#   --stop       stop at the first failed check
#
# Run it at the top of a test tree. A check is one shell command. It
# passes when the command exits with 0. The output of a check goes to
# DIR/NAME.log, and the gate prints one line for each check:
#
#   ok    unit             12 s
#   FAIL  lint             3 s   src/a.c:4: unused variable
#   skip  web              no node on the PATH
#
# The last line is "gate: N ok, N failed, N skipped (names)", and the exit
# status is 1 when a check failed, 2 for a bad option. A check that needs
# a program that the machine does not have is a skip, and the last line
# names it, so a skip is never silent.

set -u

# The checks: one line for each, with three fields split by "|":
#   name | need | command
# need is a program that must be on the PATH, or "-" for none.
# %L in a command is the folder of the logs.
checks() {
    cat <<'EOF'
build | - | make
unit  | - | make test
lint  | - | make lint
web   | node | node tools/web-test.mjs
EOF
}

logs=gate-logs
only=""
skip=""
stop=0
list=0

usage() { echo "usage: gate.sh [--logs DIR] [--list] [--only A,B] [--skip A,B] [--stop]" >&2; exit 2; }

while [ $# -gt 0 ]; do
    case $1 in
        --list) list=1 ;;
        --stop) stop=1 ;;
        --logs) [ $# -ge 2 ] || usage; logs=$2; shift ;;
        --only) [ $# -ge 2 ] || usage; only=$2; shift ;;
        --skip) [ $# -ge 2 ] || usage; skip=$2; shift ;;
        *) usage ;;
    esac
    shift
done

trim() { printf '%s' "$1" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'; }
inlist() { case ",$2," in *",$1,"*) return 0 ;; esac; return 1; }

# An unknown name in --only or --skip is an error, not a silent no-op.
names=$(checks | while IFS='|' read -r n _ _; do trim "$n"; echo; done)
for n in $(printf '%s' "$only,$skip" | tr ',' ' '); do
    printf '%s\n' "$names" | grep -qx -- "$n" || { echo "gate.sh: no check \"$n\": --list gives the names" >&2; exit 2; }
done

if [ $list -eq 1 ]; then
    checks | while IFS='|' read -r n need cmd; do printf '%-16s %s\n' "$(trim "$n")" "$(trim "$cmd")"; done
    exit 0
fi

mkdir -p "$logs" || exit 2
logs=$(cd "$logs" && pwd)
ok=0; fail=0; nskip=0; skipped=""
results=$(mktemp "${TMPDIR:-/tmp}/gate.XXXXXX") || exit 2
trap 'rm -f "$results"' EXIT

# The loop reads the list from a file, so the counts stay in this shell.
checks > "$results.list"
while IFS='|' read -r name need cmd; do
    name=$(trim "$name"); need=$(trim "$need"); cmd=$(trim "$cmd")
    [ -n "$name" ] || continue
    if [ -n "$only" ] && ! inlist "$name" "$only"; then continue; fi
    if [ -n "$skip" ] && inlist "$name" "$skip"; then
        printf 'skip  %-16s %s\n' "$name" "--skip"
        nskip=$((nskip + 1)); skipped="$skipped${skipped:+, }$name"; continue
    fi
    if [ "$need" != "-" ] && ! command -v "$need" >/dev/null 2>&1; then
        printf 'skip  %-16s no %s on the PATH\n' "$name" "$need"
        nskip=$((nskip + 1)); skipped="$skipped${skipped:+, }$name"; continue
    fi
    cmd=$(printf '%s' "$cmd" | sed "s|%L|$logs|g")
    log="$logs/$name.log"
    start=$(date +%s)
    if sh -c "$cmd" > "$log" 2>&1 < /dev/null; then
        printf 'ok    %-16s %d s\n' "$name" $(( $(date +%s) - start ))
        ok=$((ok + 1))
    else
        last=$(grep -v '^[[:space:]]*$' "$log" | tail -n 1 | cut -c1-70)
        printf 'FAIL  %-16s %d s   %s\n' "$name" $(( $(date +%s) - start )) "$last"
        fail=$((fail + 1))
        [ $stop -eq 1 ] && break
    fi
done < "$results.list"
rm -f "$results.list"

tail=""
[ -n "$skipped" ] && tail=" ($skipped)"
echo "gate: $ok ok, $fail failed, $nskip skipped$tail"
[ $fail -eq 0 ]
