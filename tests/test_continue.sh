#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# at STAMP: the time every script sees from here on, on a clock that's set to UTC.
at() {
	mkdir -p "$HOME/clock"
	cat >"$HOME/clock/date" <<-END
		#!/bin/sh
		case "\$*" in
		*%SZ*) echo ${1:0:10}T${1:11:2}:${1:13:2}:00Z ;;
		*) echo $1 ;;
		esac
	END
	chmod +x "$HOME/clock/date"
	case $PATH in
	"$HOME/clock:"*) ;;
	*) export PATH=$HOME/clock:$PATH ;;
	esac
}

# session ID [PID [BOOT]]: the session this runs in, from here on. Its UUID is uuid-ID.
session() {
	jq -cn --argjson id "$1" --argjson pid "${2:-1}" --arg boot "${3:-boot}" \
		'{ok: true, result: {session: {id: $id, session_id: "uuid-\($id)", pid: $pid, pid_started_at: "\($boot):\($pid)"}}, warnings: []}' >"$HOME/show-out"
}

# live ID...: the live sessions. sesshin lists no others, as if it had pruned them.
live() {
	jq -cn --args '{ok: true, result: {sessions: ($ARGS.positional
		| map({id: tonumber, session_id: "uuid-\(.)", liveness: "live"}))}, warnings: []}' "$@" >"$HOME/list-out"
}

# continued FILE: whether it's marked as continued.
continued() {
	jq -e '.continued != []' "$1/metadata.json" >/dev/null
}

# mark TARGET NAME [TEXT]: writes a bookmark, and sets $file to its directory.
mark() {
	file=$(printf '%s\n' "${3-## Next step}" | "$bookmark" "$1" "$2" | sed -n 's|^/shingi:continue ||p')
	[ -f "$file/metadata.json" ] || fail "mark wrote nothing"
}

# loaded FILE: that bookmark was loaded, and marked.
loaded() {
	exit_is 0
	case $out in
	"BOOKMARK:"*) ;;
	*) fail "expected a first line beginning BOOKMARK:" ;;
	esac
	has "File: $1/bookmark.md"
	continued "$1" || fail "$1 wasn't marked as continued"
}

test_case "a path loads that bookmark, says which and why, and marks it"
"$uow" implementation ABC-123 >/dev/null
at 2026-12-30-1000
session 1
mark /ABC-123/review login-fix "$(printf '## Goal\n\nFix it.')"
at 2026-12-30-1205
session 2
before=$(cat "$file/bookmark.md")
made=$(jq -c .made "$file/metadata.json")
run "$continue_sh" "$file"
loaded "$file"
has 'BOOKMARK: login-fix, 2 hours old, chosen because its path was given.'
has "$(printf '## Goal\n\nFix it.')"
lacks Warning
lacks 'already been continued'
equals "$(cat "$file/bookmark.md")" "$before"
equals "$(jq -c .made "$file/metadata.json")" "$made"
equals "$(jq -c .continued "$file/metadata.json")" '[{"at":"2026-12-30T12:05:00Z","session":2,"uuid":"uuid-2","pid":1,"pid_started_at":"boot:1","checkout":"'"$HOME"'"}]'
equals "$(find "$file" -type f | wc -l | tr -d ' ')" 2

test_case "a relative path works, or its bookmark.md, and one already continued loads again"
"$uow" research R-1 >/dev/null
mark /R-1 one
run "$continue_sh" "$file"
cd "$(dirname "$file")" || exit 1
run "$continue_sh" "./$(basename "$file")"
loaded "$file"
has 'already been continued, last at 20'
run "$continue_sh" "$file/bookmark.md"
loaded "$file"
equals "$(jq '.continued | length' "$file/metadata.json")" 3

test_case "warns when it was made in another directory"
"$uow" research R-1 >/dev/null
mkdir repo
cd repo || exit 1
git init -q -b main .
git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one
: >new
mark /R-1 one
mkdir sub
cd sub || exit 1
run "$continue_sh" "$file"
lacks Warning
cd ../..
run "$continue_sh" "$file"
has "Warning: it was made in $HOME/repo, and this session is in $HOME."

test_case "without sesshin, a path loads, and the mark names no session"
"$uow" research R-1 >/dev/null
mark /R-1 one
only_tools jq koan date mv
run "$continue_sh" "$file"
loaded "$file"
equals "$(jq -c '.continued[0] | keys' "$file/metadata.json")" '["at","checkout"]'

test_case "a path outside koan's tree, a directory that isn't a bookmark, and nothing there refuse"
"$uow" research R-1 >/dev/null
mark /R-1 one
cp -R "$file" "$HOME/2026-12-30-1000-copy"
mkdir "$(dirname "$file")/2026-12-30-1000-mine"
printf 'mine\n' >"$(dirname "$file")/2026-12-30-1000-mine/bookmark.md"
for path in "$HOME/2026-12-30-1000-copy" "$(dirname "$file")/2026-12-30-1000-mine"; do
	run "$continue_sh" "$path"
	stopped
	has "neither a bookmark nor a folder in koan's tree"
done
continued "$HOME/2026-12-30-1000-copy" && fail "the copy was marked"
run "$continue_sh" /nope/x
stopped
has "neither a bookmark nor a folder in koan's tree"

test_case "one whose metadata can't be read is skipped, and the others still load"
"$uow" research R-1 >/dev/null
mark /R-1 broken
printf '{"v": 1,\n' >"$file/metadata.json"
mark /R-1 one
run "$continue_sh"
loaded "$file"

test_case "a bookmark over the limit gives its path"
"$uow" research R-1 >/dev/null
mark /R-1 long "$(head -c 40000 /dev/zero | tr '\0' x)"
run "$continue_sh" "$file"
loaded "$file"
has "Read $file/bookmark.md in full"
lacks xxxxxxxxxx

test_case "after /clear, a session's own bookmark is picked, not the newest, though sesshin pruned the session"
"$uow" research R-1 >/dev/null
at 2026-12-30-1000
session 1 100
mark /R-1 mine
mine=$file
at 2026-12-30-1100
session 2 200
mark /R-1 other
session 3 100
live 2 3
run "$continue_sh"
loaded "$mine"
has 'chosen because session #1, earlier in this same Claude Code process, made it'
continued "$file" && fail "the other bookmark was marked"
session 4 200
run "$continue_sh"
loaded "$file"

test_case "/clear twice, with no bookmark in the middle session"
"$uow" research R-1 >/dev/null
session 1 100
mark /R-1 mine
session 3 100
run "$continue_sh"
loaded "$file"

test_case "bookmark, continue, bookmark again: the last one the process made wins"
"$uow" research R-1 >/dev/null
at 2026-12-30-1000
session 1 100
mark /R-1 first
at 2026-12-30-1100
session 2 100
run "$continue_sh"
loaded "$file"
at 2026-12-30-1200
mark /R-1 second
at 2026-12-30-1300
session 3 100
run "$continue_sh"
loaded "$file"
has 'BOOKMARK: second, 1 hour old'

test_case "a reused process ID isn't the same process"
"$uow" research R-1 >/dev/null
session 1 100 before
mark /R-1 one
session 2 100 after
run "$continue_sh"
loaded "$file"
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
	find "$HOME/koan-root" -name metadata.json -exec jq -c '.continued | select(. != [])' {} + | wc -l | tr -d ' '
}

# bound UNIT: goes to a directory bound to that unit.
bound() {
	mkdir -p "$HOME/work"
	koan bind "$1" "$HOME/work" >/dev/null || fail "koan bind failed"
	cd "$HOME/work" || exit 1
}

# elsewhere: goes to a directory that isn't in any unit, and where nothing was made.
elsewhere() {
	mkdir -p "$HOME/elsewhere"
	cd "$HOME/elsewhere" || exit 1
}

test_case "after /clear with no new bookmark, the last one used is offered first, and older work isn't loaded"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
at 2026-12-30-0900
session 1 100
mark /R-1 xwork
at 2026-12-30-1000
session 2 100
mark /R-2 ywork
at 2026-12-30-1100
session 3 100
run "$continue_sh"
loaded "$file"
at 2026-12-30-1200
session 4 100
marked=1
run "$continue_sh"
chose ywork xwork
has 'ywork, the last bookmark this Claude Code process used, is no longer waiting to be continued. That one first, then the newest.'

test_case "one waiting in this unit is picked, and one in another unit isn't considered"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
mark /R-1 one
mine=$file
mark /R-2 two
bound /R-1
run "$continue_sh"
loaded "$mine"
has 'it is the only one waiting to be continued in this checkout or its unit'

test_case "outside any unit, one made in this checkout is picked, from a subdirectory too, and in a new process"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
mkdir -p repo/sub
git init -q repo
cd repo/sub || exit 1
session 1 100
mark /R-1 one
mine=$file
elsewhere
session 2 200
mark /R-2 two
cd "$HOME/repo" || exit 1
session 3 300
run "$continue_sh"
loaded "$mine"

test_case "several waiting here are listed, newest first"
"$uow" implementation ABC-123 >/dev/null
bound /ABC-123
at 2026-12-29-1000
mark /ABC-123/review two
at 2026-12-30-1000
mark /ABC-123 one
marked=0
run "$continue_sh"
chose one two
has "path: $file"
has '(/ABC-123/review) · 24 hours old'

test_case "a session's older bookmark in the unit isn't waiting, but is found by name"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
at 2026-12-30-1000
session 1 100
mark /R-1 before-lunch
older=$file
at 2026-12-30-1100
mark /R-1 before-meeting
newer=$file
session 2 200
run "$continue_sh"
loaded "$newer"
marked=1
run "$continue_sh"
chose before-meeting before-lunch
has 'no bookmark is waiting to be continued'
run "$continue_sh" lunch
loaded "$older"

test_case "a session's bookmarks in two units are both waiting"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
at 2026-12-30-1000
session 1 100
mark /R-1 one
at 2026-12-30-1100
mark /R-2 two
session 2 200
marked=0
run "$continue_sh"
chose two one

test_case "two sessions that chose the same name are both offered, with or without the name"
"$uow" research R-1 >/dev/null
at 2026-12-30-1000
session 1 100
mark /R-1 login-review
at 2026-12-30-1100
session 2 200
mark /R-1 login-review
session 3 300
marked=0
run "$continue_sh"
chose 'login-review (/R-1, 2026-12-30-1100)' 'login-review (/R-1, 2026-12-30-1000)'
run "$continue_sh" login-review
chose 'login-review (/R-1, 2026-12-30-1100)' 'login-review (/R-1, 2026-12-30-1000)'

test_case "the only one waiting here is from a live session: it's listed, not picked"
"$uow" research R-1 >/dev/null
bound /R-1
session 2 200
mark /R-1 other
session 3 100
live 2 3
marked=0
run "$continue_sh"
chose other
has 'its session is still live'

test_case "one already continued isn't picked automatically, but is by name"
"$uow" research R-1 >/dev/null
bound /R-1
session 1 100
mark /R-1 one
session 2 100
"$continue_sh" >/dev/null
marked=1
session 3 300
run "$continue_sh"
chose one
has 'already continued'
run "$continue_sh" one
loaded "$file"
has 'already been continued'

test_case "with nothing waiting here, those waiting elsewhere are listed, without the continued ones"
"$uow" epic PAY-1 >/dev/null
"$uow" research R-2 >/dev/null
at 2026-12-29-1000
mark /PAY-1 coordinator
for n in 1 2 3 4 5; do
	at "2026-12-30-1${n}00"
	mark /R-2 "step$n"
	"$continue_sh" "$file" >/dev/null
done
elsewhere
marked=5
run "$continue_sh"
chose coordinator
has 'these are the ones waiting elsewhere'

test_case "a unit, or a phase in it, picks from that unit alone, wherever this is"
"$uow" implementation ABC-123 >/dev/null
"$uow" research R-2 >/dev/null
"$uow" research R-3 >/dev/null
at 2026-12-30-1000
session 1 100
mark /ABC-123 mine
mine=$file
at 2026-12-30-1100
mark /R-2 other
session 2 100
run "$continue_sh" /R-3
stopped
has 'no bookmarks in /R-3'
run "$continue_sh" /ABC-123/review
loaded "$mine"
has 'session #1, earlier'
continued "$file" && fail "the other unit's was marked"
elsewhere
session 3 300
marked=1
run "$continue_sh" /ABC-123
chose mine
has 'no bookmark in /ABC-123 is waiting'
at 2026-12-30-1200
session 4 400
mark /ABC-123 again
session 5 500
run "$continue_sh" /ABC-123/
loaded "$file"
has 'the only one waiting to be continued in /ABC-123.'

test_case "a unit with several waiting is listed"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
at 2026-12-30-1000
mark /R-1 one
at 2026-12-30-1100
mark /R-1 two
at 2026-12-30-1200
mark /R-2 three
marked=0
run "$continue_sh" /R-1
chose two one
has '2 bookmarks in /R-1 are waiting'

test_case "a list has at most 10"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
for n in 10 11 12 13 14 15; do
	at "2026-12-30-${n}00"
	mark /R-1 "a$n"
	mark /R-2 "b$n"
done
elsewhere
marked=0
run "$continue_sh"
chose b15 a15 b14 a14 b13 a13 b12 a12 b11 a11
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

test_case "names: here comes before elsewhere, and a session's newest of a name is taken"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
elsewhere
session 1
at 2026-12-28-1000
mark /R-1 same
at 2026-12-29-1000
mark /R-1 same
mine=$file
at 2026-12-30-1000
mark /R-2 same
bound /R-1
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
marked=0
run "$continue_sh" same
chose 'same (/R-2)' 'same (/R-1)'

test_case "without sesshin, it picks what's waiting here, and says what it can't tell"
"$uow" research R-1 >/dev/null
bound /R-1
session 1 100
mark /R-1 one
session 2 100
live 1 2
only_tools jq koan date mv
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
