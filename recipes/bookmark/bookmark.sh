#!/usr/bin/env bash
# Writes down where a session is, from the text on standard input, as a directory
# in the bookmarks/ material of the nearest unit of work, for a fresh session to go on from.
# See README.md beside this file. Refusals exit 0 and begin NOT DONE.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=recipes/lib.sh
. "$here/../lib.sh"

synopsis="bookmark.sh <folder or task> <name>, with the bookmark's text on standard input"
[ $# -eq 2 ] || usage "$synopsis"
target=$1
name=$2

say=stop
require_koan || exit 0

case $name in
'' | *[!A-Za-z0-9-]*)
	stop "the name $name can hold only letters, digits and hyphens, since it names a file. Nothing was written: run it again with a name that fits."
	exit 0
	;;
esac

text=$(cat)
case $text in
*[![:space:]]*) ;;
*)
	stop "the bookmark's text is empty. Nothing was written: run it again with the text on standard input."
	exit 0
	;;
esac

# how_to_fix CREATE FOLDER: how to get a folder and bookmark this in it, ready to paste.
how_to_fix() {
	printf '\n%s\n\n    koan folder create %s\n\nThen bookmark this session in it:\n\n    /shingi:bookmark %s %s\n' \
		"$1" "$2" "$3" "$name"
}

if ! shown=$(koan show "$target" 2>/dev/null); then
	# A path with nothing at it: perhaps the folder is still to be made.
	if [[ $target == /* ]] && jq -e '.error.kind == "not-found"' >/dev/null 2>&1 <<<"$shown"; then
		stop "nothing was bookmarked, because koan couldn't show $target: there's no such folder. Tell the user that first, then how to fix it, as below. Don't create the folder yourself."
		how_to_fix "Unless the path is a typo, create the folder:" "$(printf %q "$target")" "$target"
		printf '\n%s\n' "$shown"
		exit 0
	fi
	stop "koan couldn't show $target. Tell the user, quoting koan's message; nothing was written."
	printf '%s\n' "$shown"
	exit 0
fi
path=$(jq -r '.result.folder.path // .result.task.folder.path // empty' <<<"$shown")
if [ -z "$path" ] || [ "$path" = / ]; then
	stop "nothing was bookmarked, because $target is koan's root or sits in it, and a bookmark needs a folder. Tell the user that first, then how to fix it, as below. Don't create a folder yourself."
	how_to_fix "If there's no folder for this work yet, create one. One shared folder does for one-offs, under any name, such as:" \
		"/one-offs --title 'One-offs'" "<folder>"
	exit 0
fi
task=$(jq -r '.result.task.ref // empty' <<<"$shown")

if ! folders=$(koan folder list --limit null --fields path,ref,extra,dir 2>/dev/null); then
	stop "koan couldn't list the folders. Tell the user, quoting koan's message; nothing was written."
	printf '%s\n' "$folders"
	exit 0
fi
home=$(home_folder "$path" <<<"$folders")
dir=$(jq -r '.dir // empty' <<<"$home")
if [ -z "$dir" ]; then
	stop "koan didn't say where $path is kept. Tell the user; nothing was written."
	exit 0
fi

# What was given, when it's more than the unit itself: a unit's phases share one bookmarks/.
unit=$(jq -r .ref <<<"$home")
given=$(jq -r '.result.folder.ref // empty' <<<"$shown")
if [ -n "$task" ]; then
	about="task $task"
elif [ "$given" != "$unit" ]; then
	about="folder $given"
else
	about=
fi

unrecorded=" This session isn't recorded in it, since sesshin is missing or doesn't know the session."
if self=$(this_session); then
	unrecorded=
else
	self=null
fi

place="In $(pwd -P)"
if commit=$(git rev-parse --short HEAD 2>/dev/null); then
	branch=$(git symbolic-ref --short -q HEAD) || branch="a detached HEAD"
	place="$place, on $branch at $commit"
	changes=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')
	[ "$changes" -eq 0 ] || place="$place, with uncommitted changes ($changes in git status)"
fi

stamp=$(date +%Y-%m-%d-%H%M)
bookmark=$dir/bookmarks/$stamp-$name

# mkdir fails when it exists, so no other bookmark is written over.
if ! mkdir -p "$dir/bookmarks" 2>/dev/null || ! mkdir "$bookmark" 2>/dev/null; then
	if [ -e "$bookmark" ]; then
		stop "$bookmark already exists, and was left as it was. Run it again with another name."
	else
		stop "$bookmark couldn't be made. Tell the user."
	fi
	exit 0
fi

# metadata.json goes last: until it's there, continue doesn't take this for a bookmark.
if ! {
	{
		printf '# Bookmark: %s\n\n' "$name"
		printf '%s · %s%s  \n%s\n\n' "$stamp" "$unit" "${about:+ · $about}" "$place"
		printf 'Things may have moved since. Check the branch, the commit and any uncommitted changes in that directory, and anything under Waiting on, say where things stand, then wait for the user.\n\n'
		printf '%s\n' "$text"
	} >"$bookmark/bookmark.md" &&
		event_here "$self" "$about" | jq '{v: 1, made: ., continued: []}' >"$bookmark/metadata.json"
} 2>/dev/null; then
	rm -f "$bookmark/bookmark.md" "$bookmark/metadata.json"
	rmdir "$bookmark"
	stop "$bookmark couldn't be written. Tell the user."
	exit 0
fi

printf 'Bookmarked.%s After /clear, or in a new session, paste:\n\n/shingi:continue %s\n' "$unrecorded" "$bookmark"
