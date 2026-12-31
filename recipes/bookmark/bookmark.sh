#!/usr/bin/env bash
# Writes down where a session is, from the text on standard input, as a file in the
# bookmarks/ material of the nearest unit of work, for a fresh session to go on from.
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

if ! shown=$(koan show "$target" 2>/dev/null); then
	stop "koan couldn't show $target. Tell the user, quoting koan's message; nothing was written."
	printf '%s\n' "$shown"
	exit 0
fi
path=$(jq -r '.result.folder.path // .result.task.folder.path // empty' <<<"$shown")
if [ -z "$path" ] || [ "$path" = / ]; then
	stop "$target is koan's root or sits in it, so there's no folder to keep a bookmark in. Tell the user; nothing was written."
	exit 0
fi
task=$(jq -r '.result.task.ref // empty' <<<"$shown")

if ! folders=$(koan folder list --limit null --fields path,ref,extra,dir 2>/dev/null); then
	stop "koan couldn't list the folders. Tell the user, quoting koan's message; nothing was written."
	printf '%s\n' "$folders"
	exit 0
fi
# The nearest folder at or above it that's marked as a unit of work, or else itself.
home=$(jq -c --arg path "$path" '
	[.result.folders[] | .path as $p | select($path == $p or ($path | startswith($p + "/")))]
	| sort_by(.path | length)
	| (map(select(.extra.shingi.uow != null)) | last) // last' <<<"$folders")
dir=$(jq -r '.dir // empty' <<<"$home")
if [ -z "$dir" ]; then
	stop "koan didn't say where $path is kept. Tell the user; nothing was written."
	exit 0
fi

# What was given, when it's more than the unit itself: a unit's phases share one bookmarks/.
unit=$(jq -r .ref <<<"$home")
given=$(jq -r '.result.folder.ref // empty' <<<"$shown")
if [ -n "$task" ]; then
	within=" · task $task"
elif [ "$given" != "$unit" ]; then
	within=" · folder $given"
else
	within=
fi

session=
unrecorded=" This session isn't recorded in it, since sesshin is missing or doesn't know the session."
if self=$(this_session); then
	session=$(jq -r '"Session #\(.id) (\(.session_id))"' <<<"$self")
	unrecorded=
fi

place="In $(pwd -P)"
if commit=$(git rev-parse --short HEAD 2>/dev/null); then
	branch=$(git symbolic-ref --short -q HEAD) || branch="a detached HEAD"
	place="$place, on $branch at $commit"
	changes=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')
	[ "$changes" -eq 0 ] || place="$place, with uncommitted changes ($changes in git status)"
fi

stamp=$(date +%Y-%m-%d-%H%M)
file=$dir/bookmarks/$stamp-$name-bookmark.md
if [ -e "$file" ]; then
	stop "$file already exists, and was left as it was. Run it again with another name."
	exit 0
fi

# noclobber, so that a file made since the check above isn't lost.
if ! mkdir -p "$dir/bookmarks" 2>/dev/null || ! (
	set -C
	{
		printf '# Bookmark: %s\n\n' "$name"
		printf '%s · %s%s  \n%s\n\n' "$stamp" "$unit" "$within" "$place${session:+  
$session}"
		printf 'Things may have moved since. Check the branch, the commit, any uncommitted changes and anything under Waiting on, say where things stand, then wait for the user.\n\n'
		printf '%s\n' "$text"
	} >"$file"
) 2>/dev/null; then
	stop "$file couldn't be written. Tell the user."
	exit 0
fi

printf 'Bookmarked.%s After /clear, or in a new session, paste:\n\n/shingi:continue %s\n' "$unrecorded" "$file"
