#!/usr/bin/env bash
# Prints a bookmark that bookmark.sh wrote, for this session to go on from, and marks it
# as continued. See README.md beside this file. Refusals exit 0 and begin NOT DONE.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=recipes/lib.sh
. "$here/../lib.sh"

# Claude Code collapses a !command's output above about 30,000 characters to a preview.
limit=25000

# The skill's arguments arrive unquoted, so a path or a name with spaces is several.
wanted="$*"

say=stop
require_koan || exit 0

if ! folders=$(koan folder list --limit null --fields path,ref,extra,dir 2>/dev/null); then
	stop "koan couldn't list the folders. Tell the user, quoting koan's message."
	printf '%s\n' "$folders"
	exit 0
fi

files=()
while IFS= read -r dir; do
	for file in "$dir"/bookmarks/*-bookmark.md; do
		[ ! -f "$file" ] || files+=("$file")
	done
done < <(jq -r '.result.folders[].dir // empty' <<<"$folders")
if [ "${#files[@]}" -eq 0 ]; then
	stop "there are no bookmarks in koan's tree. Tell the user: /shingi:bookmark writes one."
	exit 0
fi

now=$(date +%Y-%m-%d-%H%M)

# Every bookmark, newest first, read from its filename, its heading, and the lines this
# script adds. A bookmark without a session line, or a folder, just has none.
bookmarks=$(awk 'FNR <= 5 || /^Continued / { print FILENAME "\t" $0 }' "${files[@]}" |
	jq -Rnc --arg now "$now" --slurpfile folders <(printf '%s\n' "$folders") '
	def minutes: strptime("%Y-%m-%d-%H%M") | mktime / 60 | floor;
	def count($n; $unit): "\($n) \($unit)\(if $n == 1 then "" else "s" end) old";
	def age: (($now | minutes) - minutes) as $m
		| if $m < 60 then count([$m, 0] | max; "minute")
			elif $m < 2880 then count($m / 60 | floor; "hour")
			else count($m / 1440 | floor; "day") end;
	($folders[0].result.folders | map({key: .dir, value: .}) | from_entries) as $by_dir
	| [inputs | index("\t") as $tab | {path: .[:$tab], line: .[$tab + 1:]}]
	| group_by(.path)
	| map(
		(map(.line)) as $lines | .[0].path as $path
		| ($path | capture("^(?<dir>.*)/bookmarks/(?<stamp>[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{4})-(?<name>.+)-bookmark\\.md$")?) as $file
		| select($file != null and ($lines[0] | startswith("# Bookmark: ")))
		| $by_dir[$file.dir] as $unit
		| (($lines[4] // "") | capture("^Session #(?<id>[0-9]+) \\((?<uuid>[0-9A-Za-z-]+)\\)$")? // null) as $session
		| {
			path: $path, name: $file.name, stamp: $file.stamp, age: ($file.stamp | age),
			unit: $unit.path, ref: $unit.ref,
			place: (($lines[2] // "") | capture(" · (?<place>(folder|task) .*?) *$")? // {} | .place),
			cwd: (($lines[3] // "") | capture("^In (?<dir>.*?)(, on .+ at [0-9a-f]+(, with uncommitted changes .*)?)? *$")? // {} | .dir),
			session: $session,
			continued: ($lines | any(test("^Continued (by #[0-9]+ \\([0-9A-Za-z-]+\\) )?at [0-9-]+$")))
		})
	| sort_by(.stamp, .path) | reverse')
if [ -z "$bookmarks" ]; then
	stop "the bookmarks couldn't be read. Tell the user."
	exit 0
fi

self=$(this_session) || self=null

# load BOOKMARK WHY: prints it, and marks it as continued.
load() {
	local path cwd by body
	path=$(jq -r .path <<<"$1")
	jq -r --arg why "$2" '"BOOKMARK: \(.name), \(.age), chosen because \($why).\nFile: \(.path)"' <<<"$1"
	cwd=$(jq -r '.cwd // empty' <<<"$1")
	if [ -n "$cwd" ] && [ "$cwd" != "$(pwd -P)" ]; then
		printf 'Warning: it was made in %s, and this session is in %s.\n' "$cwd" "$(pwd -P)"
	fi
	if [ "$(jq -r .continued <<<"$1")" = true ]; then
		printf 'It has already been continued, as its last lines say.\n'
	fi
	body=$(cat "$path")
	by=$(jq -r 'if . == null then "" else "by #\(.id) (\(.session_id)) " end' <<<"$self")
	if ! { printf '\nContinued %sat %s\n' "$by" "$now" >>"$path"; } 2>/dev/null; then
		printf "Warning: the file couldn't be marked as continued, so it may be offered again.\n"
	fi
	if [ "${#body}" -le "$limit" ]; then
		printf '\n%s\n' "$body"
	else
		printf '\n(Too long to print here, at %s characters. Read %s in full first.)\n' "${#body}" "$path"
	fi
}

case $wanted in
*/* | *.md)
	while IFS= read -r bookmark; do
		if [ "$wanted" -ef "$(jq -r .path <<<"$bookmark")" ]; then
			load "$bookmark" "its path was given"
			exit 0
		fi
	done < <(jq -c '.[]' <<<"$bookmarks")
	if [ -e "$wanted" ]; then
		stop "$wanted isn't a bookmark in koan's tree. Tell the user; nothing was loaded."
	else
		stop "$wanted doesn't exist. Tell the user; nothing was loaded."
	fi
	exit 0
	;;
esac

stop "give the path of a bookmark. Tell the user."
