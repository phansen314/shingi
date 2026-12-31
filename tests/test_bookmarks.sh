#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# at TIME: the time bookmark.sh sees from here on, as YYYY-MM-DD-HHMM, on a clock set to UTC.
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

# session ID: the session this runs in, from here on. Its UUID is uuid-ID.
session() {
	jq -cn --argjson id "$1" '{ok: true, result: {session: {id: $id, session_id: "uuid-\($id)", pid: $id, pid_started_at: "boot:1"}}, warnings: []}' >"$HOME/show-out"
}

# mark TARGET NAME: writes a bookmark, and sets $file to its directory.
mark() {
	file=$(printf 'text\n' | "$bookmark" "$1" "$2" | sed -n 's|^/shingi:continue ||p')
	[ -f "$file/metadata.json" ] || fail "mark wrote nothing"
}

# list: runs the recipe, which must print one envelope and nothing else.
list() {
	run "$bookmarks_sh"
	exit_is 0
	equals "$(jq -c '[.ok, .warnings]' <<<"$out")" '[true,[]]'
}

# each FILTER: that filter's value for each bookmark listed, in order.
each() {
	jq -c "[.result.bookmarks[] | $1]" <<<"$out"
}

# failed: exit 1, and one JSON object that says so.
failed() {
	[ "$rc" -eq 1 ] || fail "exit $rc, expected 1"
	equals "$(jq -c '[.ok, (.error.message | type)]' <<<"$out")" '[false,"string"]'
}

test_case "no folders, or no bookmarks, is an empty list"
list
equals "$(each .)" '[]'
"$uow" research R-1 >/dev/null
list
equals "$(each .)" '[]'

test_case "one, with every field, and its metadata as it is"
"$uow" implementation ABC-123 >/dev/null
session 12
mark /ABC-123/review login-fix
list
equals "$(each 'keys_unsorted')" '[["path","name","unit","about","waiting","made","continued"]]'
equals "$(each '[.path, .name, .unit, .waiting]')" "[[\"$file\",\"login-fix\",\"/ABC-123\",true]]"
equals "$(each .about)" "$(jq -c '[.made.about]' "$file/metadata.json")"
[[ $(each .about) == *"/ABC-123/review"* ]] || fail "about doesn't name the folder given"
equals "$(each '[.made, .continued]')" "$(jq -c '[[.made, .continued]]' "$file/metadata.json")"

test_case "several, in several units, newest first"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
koan folder create /one-offs >/dev/null
at 2026-12-30-1000
session 1
mark /R-2 second
at 2026-12-29-1000
session 2
mark /R-1 first
at 2026-12-31-1000
session 3
mark /one-offs third
list
equals "$(each '[.name, .unit, .about]')" '[["third","/one-offs",null],["second","/R-2",null],["first","/R-1",null]]'

test_case "waiting: not once its session made a newer one in the unit, nor once continued"
"$uow" research R-1 >/dev/null
"$uow" research R-2 >/dev/null
session 1
at 2026-12-30-1000
mark /R-1 replaced
at 2026-12-30-1001
mark /R-1 newest
at 2026-12-30-1002
mark /R-2 other-unit
session 2
at 2026-12-30-1003
mark /R-1 other-session
session 3
at 2026-12-30-1004
mark /R-1 resumed
"$continue_sh" "$file" >/dev/null
list
equals "$(each '[.name, .waiting]')" '[["resumed",false],["other-session",true],["other-unit",true],["newest",true],["replaced",false]]'
# With none here, continue offers the same ones.
mkdir away
cd away || exit 1
waiting=$(each 'select(.waiting) | .path')
session 9
run "$continue_sh"
equals "$(sed -n 's/^path: //p' <<<"$out" | jq -Rnc '[inputs]')" "$waiting"

test_case "continued more than once has an entry for each, oldest first"
"$uow" research R-1 >/dev/null
session 1
at 2026-12-30-1000
mark /R-1 one
for id in 2 3; do
	session "$id"
	at "2026-12-30-110$id"
	"$continue_sh" "$file" >/dev/null
done
list
equals "$(each '[.waiting, [.continued[] | .session, .at]]')" '[[false,[2,"2026-12-30T11:02:00Z",3,"2026-12-30T11:03:00Z"]]]'

test_case "made without sesshin, each stands alone, and sesshin isn't needed to list them"
"$uow" research R-1 >/dev/null
at 2026-12-30-1000
mark /R-1 one
at 2026-12-30-1001
mark /R-1 two
only_tools jq koan
list
equals "$(each '[.name, .waiting, .made.session]')" '[["two",true,null],["one",true,null]]'

test_case "metadata that can't be read is skipped, and the rest are listed"
"$uow" research R-1 >/dev/null
n=0
for name in good broken good cut good empty good wrong good locked good; do
	n=$((n + 1))
	at "2026-12-30-10$((10 + n))"
	mark /R-1 "$name"
	case $name in
	broken) printf '{"v": 1,\n' >"$file/metadata.json" ;;
	cut) printf '{"v": 1,' >"$file/metadata.json" ;;
	empty) : >"$file/metadata.json" ;;
	wrong) printf '{"v": 1, "made": 3, "continued": []}\n' >"$file/metadata.json" ;;
	# A link to itself can't be opened, even by root.
	locked) rm "$file/metadata.json" && ln -s metadata.json "$file/metadata.json" ;;
	esac
done
chmod 000 "$file/metadata.json"
list
[ "$(id -u)" -eq 0 ] || equals "$(each .name)" '["good","good","good","good","good"]'
chmod 600 "$file/metadata.json"
list
equals "$(each .name)" '["good","good","good","good","good","good"]'

test_case "an impossible date in one's name doesn't stop the rest"
"$uow" research R-1 >/dev/null
at 2026-12-30-1000
mark /R-1 one
cp -R "$file" "$(dirname "$file")/2026-13-45-9999-odd"
list
[[ $(each .name) == *'"one"'* ]] || fail "the good one is missing"

test_case "it changes nothing"
"$uow" research R-1 >/dev/null
session 1
mark /R-1 one
# state: what's in every bookmark, every path in the tree, and all koan knows.
state() {
	(cd "$HOME/koan-root" && find . -type f -path '*/bookmarks/*' -exec cksum {} + | sort)
	find "$HOME/koan-root/tree" | sort
	koan export
}
before=$(state)
list
equals "$(state)" "$before"

test_case "koan or jq missing, or koan failing, is JSON too, and exits 1"
only_tools jq
run "$bookmarks_sh"
failed
has "koan isn't on PATH"
export PATH=$repo/tests/stub:$real_path
only_tools_dir=$scratch/nojq
mkdir -p "$only_tools_dir"
for tool in bash cat dirname env koan; do
	ln -s "$(command -v "$tool")" "$only_tools_dir/$tool"
done
out=$(PATH=$only_tools_dir "$bookmarks_sh" 2>&1)
rc=$?
failed
has "jq isn't on PATH"
rm -rf "$HOME/koan-root"
run "$bookmarks_sh"
failed
has "koan couldn't list the folders: "

test_case "bad usage exits 2"
run "$bookmarks_sh" extra
exit_is 2
has 'usage: bookmarks.sh'

finish
