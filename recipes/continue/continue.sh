#!/usr/bin/env bash
# Prints a bookmark that bookmark.sh wrote, for this session to go on from, and marks it
# as continued. When it can't tell which one is meant, it lists them and marks nothing.
# See README.md beside this file. Refusals exit 0 and begin NOT DONE.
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
sessions=$(say=: require_sesshin && sesshin list --liveness all --include-headless \
	--fields pid,pid_started_at,started_at,ended_at,liveness 2>/dev/null | jq -ce '.result.sessions' 2>/dev/null) || sessions=null

# Set only where the choice depends on what sesshin knows.
note=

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
	[ -z "$note" ] || printf '%s\n' "$note"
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

if [ "$sessions" = null ]; then
	note="sesshin isn't available, so this can't tell which session was cleared, or which are still live."
elif [ "$self" = null ]; then
	note="sesshin doesn't know this session, so this can't tell which session was cleared."
fi

if [ -z "$wanted" ]; then
	# After /clear, the session before this one ran in the same process. Go back through
	# them to the first whose newest bookmark hasn't been continued.
	found=$(jq -c --argjson self "$self" --slurpfile sessions <(printf '%s\n' "$sessions") '
		. as $bookmarks
		| [($sessions[0] // [])[] | select($self.pid != null and .pid == $self.pid
			and .pid_started_at == $self.pid_started_at and .session_id != $self.session_id)]
		| sort_by(.ended_at // .started_at) | reverse
		| first(.[] as $earlier
			| first($bookmarks[] | select(.session.uuid == $earlier.session_id))
			| select(.continued | not)) // empty' <<<"$bookmarks")
	if [ -n "$found" ]; then
		load "$found" "session #$(jq -r .session.id <<<"$found"), earlier in this same Claude Code process, made it"
		exit 0
	fi
fi

unit=null
if where=$(koan where --here 2>/dev/null); then
	unit=$(jq -r '.result.folder.path // empty' <<<"$where")
	unit=$(home_folder "$unit" <<<"$folders" | jq '.path')
fi

# What to do: load the one item, choose among them, or, with none, nothing.
choice=$(jq -c --arg name "${wanted// /-}" --argjson unit "${unit:-null}" --slurpfile sessions <(printf '%s\n' "$sessions") '
	# The same name in two units is two names.
	def newest_each: group_by([.unit, (.name | ascii_downcase)]) | map(.[0]) | sort_by(.stamp, .path) | reverse;
	([($sessions[0] // [])[] | select(.liveness != "ended") | .session_id]) as $live
	| ($name | ascii_downcase) as $like
	| map(.live = (.session.uuid as $uuid | $uuid != null and ($live | index($uuid) != null)))
	| . as $all
	| map(select($unit != null and .unit == $unit)) as $here
	| if $name != "" then
		def exact: map(select((.name | ascii_downcase) == $like));
		def partial: map(select(.name | ascii_downcase | contains($like)));
		first(($here | exact), ($all | exact), ($here | partial), ($all | partial), [] | select(length > 0)) // []
		| newest_each
		| if length == 1 then {do: "load", why: "it is the newest bookmark whose name matches \($name), in \(.[0].unit)"}
			elif length > 1 then {do: "choose", why: "several bookmarks match \($name)"}
			else {do: "stop"} end + {items: .}
	else
		($here | newest_each | map(select(.continued | not)))
		| if length == 1 and (.[0].live | not) then
				{do: "load", why: "it is the only one in \($unit) not yet continued", items: .}
			elif length == 1 then
				{do: "choose", why: "the only bookmark in \($unit) not yet continued is from a session that is still live", items: .}
			elif length > 1 then
				{do: "choose", why: "\(length) bookmarks in \($unit) have not been continued", items: .}
			else
				{do: "choose", items: $all, why: (if $unit == null then "this directory is not in a koan folder" else "nothing in \($unit) is waiting to be continued" end
					+ ", so these are the latest from every unit")}
			end
	end' <<<"$bookmarks")

case $(jq -r .do <<<"$choice") in
load)
	[ -z "$wanted" ] || note=
	load "$(jq -c '.items[0]' <<<"$choice")" "$(jq -r .why <<<"$choice")"
	;;
choose)
	jq -r --arg note "$note" '
		(.items | length) as $total
		| (.items[:10] | map(.label = .name)) as $items
		| ($items | group_by(.label) | map(select(length > 1) | .[].path)) as $same
		| ($items | map(if .path as $p | $same | index($p) then .label = "\(.name) (\(.unit))" else . end)) as $items
		| ($items | group_by(.label) | map(select(length > 1) | .[].path)) as $same
		| ($items | map(if .path as $p | $same | index($p) then .label = "\(.name) (\(.unit), \(.stamp))" else . end)) as $items
		| "CHOOSE: \(.why). Newest first\(if $total > 10 then ", 10 of \($total)" else "" end).",
			(if $note == "" then empty else $note end),
			($items[] | "",
				"label: \(.label)",
				"description: \([.place // .ref, .age, (if .continued then "already continued" else empty end),
					(if .live then "its session is still live" else empty end)] | join(" · "))",
				"path: \(.path)")' <<<"$choice"
	;;
*)
	stop "no bookmark's name matches $wanted. Tell the user; /shingi:continue with nothing after it finds one."
	;;
esac
