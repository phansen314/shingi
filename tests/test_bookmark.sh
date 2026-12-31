#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# mark TARGET NAME [TEXT]: runs the recipe with TEXT on standard input.
mark() {
	out=$(printf '%s\n' "${3-## Next step}" | "$bookmark" "$1" "$2" 2>&1)
	rc=$?
}

# written: the path in the line to paste, the bookmark's directory.
written() {
	sed -n 's|^/shingi:continue ||p' <<<"$out"
}

# made: what the metadata of the one written records.
made() {
	jq -c .made "$(written)/metadata.json"
}

dir_of() {
	koan show "$1" | jq -r .result.folder.dir
}

# bookmarks: how many there are, anywhere in the koan root.
bookmarks() {
	find "$HOME/koan-root" -path '*/bookmarks/*' -name bookmark.md | wc -l | tr -d ' '
}

task_in() {
	koan task list "$1" --direct --fields gate --limit null | jq -r '[.result.tasks[] | select(.gate == null)][0].id'
}

test_case "writes a timestamped, named directory in the unit's bookmarks, and the line to paste"
"$uow" implementation ABC-123 >/dev/null
mark /ABC-123 login-fix "$(printf '## Goal\n\nFix it.')"
exit_is 0
lacks 'NOT DONE'
file=$(written)
[[ $file =~ ^"$(dir_of /ABC-123)"/bookmarks/[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{4}-login-fix$ ]] || fail "unexpected path $file"
equals "$(find "$file" -type f | wc -l | tr -d ' ')" 2
equals "$(jq -c '[.v, .continued]' "$file/metadata.json")" '[1,[]]'
made=$(made)
out=$(cat "$file/bookmark.md")
has '# Bookmark: login-fix'
has '(/ABC-123)'
has "In $HOME"
has 'then wait for the user'
has "$(printf '## Goal\n\nFix it.')"
lacks 'task @'
lacks 'folder @'
equals "$(jq -c '[.checkout, .uuid, .about]' <<<"$made")" "[\"$HOME\",null,null]"

test_case "the session is recorded, when sesshin knows it"
"$uow" research R-1 >/dev/null
printf '%s\n' '{"ok":true,"result":{"session":{"id":12,"session_id":"0b6c5a3e-aaaa","pid":4945,"pid_started_at":"boot:9"}},"warnings":[]}' >"$HOME/show-out"
mark /R-1 one
exit_is 0
lacks "isn't recorded"
equals "$(made | jq -c '[.session, .uuid, .pid, .pid_started_at]')" '[12,"0b6c5a3e-aaaa",4945,"boot:9"]'
made | jq -e '.at | fromdateiso8601' >/dev/null || fail "the time isn't in UTC with seconds"

test_case "without sesshin, or outside a session, it's written, and says so"
"$uow" research R-1 >/dev/null
mark /R-1 one
exit_is 0
lacks 'NOT DONE'
has "isn't recorded"
[ -f "$(written)/metadata.json" ] || fail "nothing was written"
only_tools jq koan git date mkdir wc tr sed
mark /R-1 two
has "isn't recorded"
[ -f "$(written)/metadata.json" ] || fail "nothing was written"

test_case "a phase, its task and the unit share one folder, and the task is named"
"$uow" implementation ABC-123 >/dev/null
id=$(task_in /ABC-123/research)
mark /ABC-123/research one
equals "$(dirname "$(written)")" "$(dir_of /ABC-123)/bookmarks"
out=$(cat "$(written)/bookmark.md")
has " · folder @"
has "(/ABC-123/research)"
mark "@$id" two
equals "$(made | jq -r .about)" "task @$id (/ABC-123/research)"
equals "$(dirname "$(written)")" "$(dir_of /ABC-123)/bookmarks"
out=$(cat "$(written)/bookmark.md")
has "task @$id (/ABC-123/research)"
lacks "folder @"
equals "$(bookmarks)" 2

test_case "in an epic, it goes in the nearest unit, not the epic"
"$uow" epic PAY-1 >/dev/null
"$uow" implementation ABC-123 --in /PAY-1 >/dev/null
mark /PAY-1/ABC-123/spec one
equals "$(dirname "$(written)")" "$(dir_of /PAY-1/ABC-123)/bookmarks"
mark /PAY-1 two
equals "$(dirname "$(written)")" "$(dir_of /PAY-1)/bookmarks"

test_case "outside any unit, it goes in the folder itself"
koan folder create /work/api --parents >/dev/null 2>&1 || { koan folder create /work >/dev/null; koan folder create /work/api >/dev/null; }
mark /work/api one
exit_is 0
equals "$(dirname "$(written)")" "$(dir_of /work/api)/bookmarks"

test_case "the text is kept as it is, shell characters and all"
"$uow" research R-1 >/dev/null
# shellcheck disable=SC2016 # literal on purpose
text='It'\''s `$HOME` and $(date), 100% \n "quoted"'
mark /R-1 raw "$text"
out=$(cat "$(written)/bookmark.md")
has "$text"

test_case "says the git branch and commit, when there is one"
"$uow" research R-1 >/dev/null
mkdir repo
cd repo || exit 1
git init -q -b main .
git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one
mark /R-1 one
out=$(cat "$(written)/bookmark.md")
has "In $HOME/repo, on main at $(git rev-parse --short HEAD)"
lacks 'with uncommitted'
mkdir sub
cd sub || exit 1
mark /R-1 below
equals "$(made | jq -r .checkout)" "$HOME/repo"
cd ..
git checkout -q --detach
mark /R-1 two
out=$(cat "$(written)/bookmark.md")
has "In $HOME/repo, on a detached HEAD at $(git rev-parse --short HEAD)"
: >staged
git add staged
: >untracked
mark /R-1 three
out=$(cat "$(written)/bookmark.md")
has "at $(git rev-parse --short HEAD), with uncommitted changes (2 in git status)"

test_case "changes nothing in koan"
"$uow" implementation ABC-123 >/dev/null
before=$(koan export /ABC-123)
mark /ABC-123 one
equals "$(koan export /ABC-123)" "$before"

test_case "an existing bookmark refuses, and is left as it was"
"$uow" research R-1 >/dev/null
mkdir -p "$scratch/clock"
printf '#!/bin/sh\necho 2026-12-30-1615\n' >"$scratch/clock/date"
chmod +x "$scratch/clock/date"
export PATH=$scratch/clock:$PATH
mark /R-1 same first
exit_is 0
file=$(written)
equals "$(basename "$file")" 2026-12-30-1615-same
mark /R-1 same second
stopped
has 'already exists'
out=$(cat "$file/bookmark.md")
has first
lacks second

test_case "bad names, empty text and unknown places refuse, and write nothing"
"$uow" research R-1 >/dev/null
for name in a/b ../x 'a b' a.b ''; do
	mark /R-1 "$name"
	stopped
done
mark /R-1 empty ''
stopped
has 'empty'
mark /R-1 blank '  '
stopped
mark /nope one
stopped
has "koan couldn't show /nope"
has '"ok":false'
mark "$(new_task loose)" one
stopped
mark / one
stopped
equals "$(bookmarks)" 0

test_case "koan's root, or a task in it, says first that nothing was bookmarked, then how to fix it"
for target in / "@$(new_task loose)"; do
	mark "$target" zsh-prompt
	stopped
	[[ $out == "NOT DONE: nothing was bookmarked"* ]] || fail "it doesn't say so first"
	has "koan folder create /one-offs --title 'One-offs'"
	has '/shingi:bookmark <folder> zsh-prompt'
	lacks 'koan bind'
done
equals "$(bookmarks)" 0

test_case "a folder that doesn't exist gives the command to create it, which works"
mark '/one offs' zsh-prompt
stopped
mark /one-offs zsh-prompt
stopped
[[ $out == "NOT DONE: nothing was bookmarked"* ]] || fail "it doesn't say so first"
has '/shingi:bookmark /one-offs zsh-prompt'
koan show /one-offs >/dev/null 2>&1 && fail "the script created the folder"
create=$(sed -n 's/^ *\(koan folder create .*\)/\1/p' <<<"$out")
equals "$create" 'koan folder create /one-offs'
bash -c "$create" >/dev/null
mark /one-offs zsh-prompt
exit_is 0
equals "$(dirname "$(written)")" "$(dir_of /one-offs)/bookmarks"

test_case "a task that doesn't exist gives koan's message, and no command to create a folder"
mark @999 one
stopped
has "koan couldn't show @999"
lacks 'koan folder create'

test_case "a folder that can't be written to refuses"
"$uow" research R-1 >/dev/null
: >"$(dir_of /R-1)/bookmarks"
mark /R-1 one
stopped
has "couldn't"

test_case "koan missing"
only_tools jq
mark /R-1 one
stopped
has "koan isn't on PATH"

test_case "bad usage exits 2"
run "$bookmark"
exit_is 2
run "$bookmark" /R-1
exit_is 2
run "$bookmark" /R-1 one two
exit_is 2

finish
