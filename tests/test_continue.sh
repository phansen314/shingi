#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# at STAMP: the time every script sees from here on.
at() {
	mkdir -p "$HOME/clock"
	printf '#!/bin/sh\necho %s\n' "$1" >"$HOME/clock/date"
	chmod +x "$HOME/clock/date"
	case $PATH in
	"$HOME/clock:"*) ;;
	*) export PATH=$HOME/clock:$PATH ;;
	esac
}

# session ID [PID]: the session this runs in, from here on. Its UUID is uuid-ID.
session() {
	jq -cn --argjson id "$1" --argjson pid "${2:-1}" \
		'{ok: true, result: {session: {id: $id, session_id: "uuid-\($id)", pid: $pid, pid_started_at: "boot:\($pid)"}}, warnings: []}' >"$HOME/show-out"
}

# sessions ID:PID[:live]...: every session sesshin lists, in the order they ended.
sessions() {
	jq -cn --args '{ok: true, result: {sessions: ($ARGS.positional | to_entries | map((.value | split(":")) as $s
		| {id: ($s[0] | tonumber), session_id: "uuid-\($s[0])", pid: ($s[1] | tonumber), pid_started_at: "boot:\($s[1])",
			started_at: "2026-12-30T00:00:00Z", liveness: ($s[2] // "ended"),
			ended_at: (if $s[2] then null else "2026-12-30T10:\(10 + .key):00Z" end)}))}, warnings: []}' "$@" >"$HOME/list-out"
}

# mark TARGET NAME [TEXT]: writes a bookmark, and sets $file to its path.
mark() {
	file=$(printf '%s\n' "${3-## Next step}" | "$bookmark" "$1" "$2" | sed -n 's|^/shingi:continue ||p')
	[ -f "$file" ] || fail "mark wrote nothing"
}

# loaded FILE: that bookmark was loaded, and marked.
loaded() {
	exit_is 0
	case $out in
	"BOOKMARK:"*) ;;
	*) fail "expected a first line beginning BOOKMARK:" ;;
	esac
	has "File: $1"
	grep -q '^Continued ' "$1" || fail "$1 wasn't marked as continued"
}

test_case "a path loads that bookmark, says which and why, and marks it"
"$uow" implementation ABC-123 >/dev/null
at 2026-12-30-1000
session 1
mark /ABC-123/review login-fix "$(printf '## Goal\n\nFix it.')"
at 2026-12-30-1205
session 2
before=$(cat "$file")
run "$continue_sh" "$file"
loaded "$file"
has 'BOOKMARK: login-fix, 2 hours old, chosen because its path was given.'
has "$(printf '## Goal\n\nFix it.')"
lacks Warning
lacks 'already been continued'
equals "$(cat "$file")" "$before"$'\n\n''Continued by #2 (uuid-2) at 2026-12-30-1205'

test_case "a relative path works, and one already continued loads again"
"$uow" research R-1 >/dev/null
mark /R-1 one
run "$continue_sh" "$file"
cd "$(dirname "$file")" || exit 1
run "$continue_sh" "$(basename "$file")"
loaded "$file"
has 'already been continued'

test_case "warns when it was made in another directory"
"$uow" research R-1 >/dev/null
mkdir repo
cd repo || exit 1
git init -q -b main .
git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one
: >new
mark /R-1 one
run "$continue_sh" "$file"
lacks Warning
cd ..
run "$continue_sh" "$file"
has "Warning: it was made in $HOME/repo, and this session is in $HOME."

test_case "without sesshin, a path loads, and the mark names no session"
"$uow" research R-1 >/dev/null
mark /R-1 one
only_tools jq koan date awk grep
run "$continue_sh" "$file"
loaded "$file"
grep -Eq '^Continued at [0-9-]+$' "$file" || fail "the mark isn't as expected"

test_case "the old format loads"
"$uow" research R-1 >/dev/null
mark /R-1 one
{
	printf '# Bookmark: one\n\n2026-12-29-1000 · @1 (/R-1)  \nIn %s\n\nThings may have moved since.\n\n## Goal\n\nOld.\n' "$HOME"
} >"$file"
run "$continue_sh" "$file"
loaded "$file"
has 'Old.'
lacks Warning

test_case "a path outside koan's tree, a file that isn't a bookmark, and no file refuse"
"$uow" research R-1 >/dev/null
mark /R-1 one
cp "$file" "$HOME/2026-12-30-1000-copy-bookmark.md"
printf 'mine\n' >"$(dirname "$file")/2026-12-30-1000-mine-bookmark.md"
printf 'notes\n' >"$(dirname "$file")/notes.md"
for path in "$HOME/2026-12-30-1000-copy-bookmark.md" "$(dirname "$file")/2026-12-30-1000-mine-bookmark.md" "$(dirname "$file")/notes.md"; do
	before=$(cat "$path")
	run "$continue_sh" "$path"
	stopped
	has "isn't a bookmark in koan's tree"
	equals "$(cat "$path")" "$before"
done
run "$continue_sh" /nope/x.md
stopped
has "doesn't exist"

test_case "a bookmark over the limit gives its path"
"$uow" research R-1 >/dev/null
mark /R-1 long "$(head -c 40000 /dev/zero | tr '\0' x)"
run "$continue_sh" "$file"
loaded "$file"
has "Read $file in full"
lacks xxxxxxxxxx

test_case "after /clear, a session's own bookmark is picked, not the newest"
"$uow" research R-1 >/dev/null
at 2026-12-30-1000
session 1 100
mark /R-1 mine
mine=$file
at 2026-12-30-1100
session 2 200
mark /R-1 other
session 3 100
sessions 1:100 2:200:live 3:100:live
run "$continue_sh"
loaded "$mine"
has 'chosen because session #1, earlier in this same Claude Code process, made it'
grep -q '^Continued ' "$file" && fail "the other bookmark was marked"

test_case "/clear twice, with no bookmark in the middle session"
"$uow" research R-1 >/dev/null
session 1 100
mark /R-1 mine
session 3 100
sessions 1:100 2:100 3:100:live
run "$continue_sh"
loaded "$file"

test_case "the latest earlier session wins, by when it ended, with its newest bookmark"
"$uow" research R-1 >/dev/null
at 2026-12-30-1000
session 5 100
mark /R-1 first
at 2026-12-30-1100
mark /R-1 second
second=$file
at 2026-12-30-1200
session 6 100
mark /R-1 third
session 7 100
sessions 6:100 5:100 7:100:live
run "$continue_sh"
loaded "$second"

test_case "a reused process ID isn't the same process"
"$uow" research R-1 >/dev/null
session 1 100
mark /R-1 one
session 2 100
sessions 1:100 2:100:live
jq -c '.result.sessions[0].pid_started_at = "another boot"' "$HOME/list-out" >"$HOME/list-new"
mv "$HOME/list-new" "$HOME/list-out"
run "$continue_sh"
lacks 'same Claude Code process'

# chose LABEL...: exactly these labels, in order, and no bookmark was marked by the listing.
chose() {
	exit_is 0
	case $out in
	"CHOOSE:"*) ;;
	*) fail "expected a first line beginning CHOOSE:" ;;
	esac
	equals "$(sed -n 's/^label: //p' <<<"$out")" "$(printf '%s\n' "$@")"
	equals "$(marks)" "$marked"
}

# marks: how many bookmarks are marked as continued.
marks() {
	grep -rl '^Continued ' "$HOME/koan-root" 2>/dev/null | wc -l | tr -d ' '
}

# bound UNIT: goes to a directory bound to that unit.
bound() {
	mkdir -p "$HOME/work"
	koan bind "$1" "$HOME/work" >/dev/null || fail "koan bind failed"
	cd "$HOME/work" || exit 1
}

test_case "one candidate in this unit is picked, and one in another unit isn't considered"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
bound /R-1
mark /R-1 one
mine=$file
mark /R-2 two
sessions
run "$continue_sh"
loaded "$mine"
has "it is the only one in /R-1 not yet continued"

test_case "several candidates in this unit are listed, newest first, one a name"
"$uow" implementation ABC-123 >/dev/null
bound /ABC-123
at 2026-12-28-1000
mark /ABC-123 one
at 2026-12-29-1000
mark /ABC-123/review two
at 2026-12-30-1000
mark /ABC-123 one
newest=$file
marked=0
run "$continue_sh"
chose one two
has "path: $newest"
has '(/ABC-123/review) · 24 hours old'

test_case "the only candidate is from a live session: it's listed, not picked"
"$uow" research R-1 >/dev/null
bound /R-1
session 2 200
mark /R-1 other
session 3 100
sessions 2:200:live 3:100:live
marked=0
run "$continue_sh"
chose other
has 'its session is still live'

test_case "a name's newest was continued: its older ones don't surface"
"$uow" research R-1 >/dev/null
bound /R-1
at 2026-12-29-1000
mark /R-1 one
at 2026-12-30-1000
mark /R-1 one
"$continue_sh" "$file" >/dev/null
mark /R-1 two
run "$continue_sh"
loaded "$file"

test_case "one already continued isn't picked automatically, but is by name, sessions pruned or not"
"$uow" research R-1 >/dev/null
bound /R-1
session 1 100
mark /R-1 one
session 2 100
sessions 1:100 2:100:live
"$continue_sh" >/dev/null
marked=1
run "$continue_sh"
chose one
has 'already continued'
has 'nothing in /R-1 is waiting'
sessions 2:100:live
run "$continue_sh"
chose one
has 'already continued'
run "$continue_sh" one
loaded "$file"
has 'already been continued'

test_case "a bookmark whose session was pruned is still a candidate"
"$uow" research R-1 >/dev/null
bound /R-1
session 1 100
mark /R-1 one
session 2 100
sessions 2:100:live
run "$continue_sh"
loaded "$file"

test_case "outside any unit, the latest 10 from every unit are listed"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
for n in 10 11 12 13 14 15; do
	at "2026-12-30-${n}00"
	mark /R-1 "a$n"
	mark /R-2 "b$n"
done
marked=0
run "$continue_sh"
chose b15 a15 b14 a14 b13 a13 b12 a12 b11 a11
has "this directory is not in a koan folder"
has '10 of 12'

test_case "names: exact beats partial, even in another unit, and case is ignored"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
bound /R-1
mark /R-1 login-fix-review
partial=$file
mark /R-2 Login-Fix
exact=$file
run "$continue_sh" login-fix
loaded "$exact"
run "$continue_sh" login fix
loaded "$exact"
run "$continue_sh" REVIEW
loaded "$partial"

test_case "names: this unit comes before the others, and the newest of a name is taken"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
bound /R-1
at 2026-12-28-1000
mark /R-1 same
at 2026-12-29-1000
mark /R-1 same
mine=$file
at 2026-12-30-1000
mark /R-2 same
run "$continue_sh" same
loaded "$mine"

test_case "names: several that match are listed, and none is refused"
"$uow" research R-1 >/dev/null
at 2026-12-30-1000
mark /R-1 login-fix
at 2026-12-30-1100
mark /R-1 login-review
marked=0
run "$continue_sh" login
chose login-review login-fix
has 'several bookmarks match login'
run "$continue_sh" nope
stopped
has "no bookmark's name matches nope"
equals "$(marks)" 0

test_case "the same name in two units is listed, with labels that differ"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
at 2026-12-30-1000
mark /R-1 same
at 2026-12-30-1100
mark /R-2 same
at 2026-12-30-1200
mark /R-2 same
marked=0
run "$continue_sh" same
chose 'same (/R-2)' 'same (/R-1)'
run "$continue_sh"
chose 'same (/R-2, 2026-12-30-1200)' 'same (/R-2, 2026-12-30-1100)' 'same (/R-1)'

test_case "without sesshin, it picks by unit, and says what it can't tell"
"$uow" research R-1 >/dev/null
bound /R-1
session 1 100
mark /R-1 one
session 2 100
sessions 1:100:live 2:100:live
only_tools jq koan date awk grep
run "$continue_sh"
loaded "$file"
has "sesshin isn't available"

test_case "koan missing"
only_tools jq
run "$continue_sh"
stopped
has "koan isn't on PATH"

test_case "no bookmarks at all"
run "$continue_sh"
stopped
has 'no bookmarks'

finish
