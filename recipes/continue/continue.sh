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
	for file in "$dir"/bookmarks/*/metadata.json; do
		[ ! -f "$file" ] || files+=("$file")
	done
done < <(jq -r '.result.folders[].dir // empty' <<<"$folders")
if [ "${#files[@]}" -eq 0 ]; then
	stop "there are no bookmarks in koan's tree. Tell the user: /shingi:bookmark writes one."
	exit 0
fi

now=$(date +%Y-%m-%d-%H%M)

# Every bookmark, newest first, read from its directory's name and its metadata.json. A
# directory whose metadata.json isn't as bookmark.sh wrote it is skipped.
#
# It's waiting when it hasn't been continued, and its session made no newer one in the unit.
bookmarks=$(jq -Rnc --arg now "$now" --slurpfile folders <(printf '%s\n' "$folders") '
	def minutes: strptime("%Y-%m-%d-%H%M") | mktime / 60 | floor;
	def count($n; $unit): "\($n) \($unit)\(if $n == 1 then "" else "s" end) old";
	def age: (($now | minutes) - minutes) as $m
		| if $m < 60 then count([$m, 0] | max; "minute")
			elif $m < 2880 then count($m / 60 | floor; "hour")
			else count($m / 1440 | floor; "day") end;
	($folders[0].result.folders | map({key: .dir, value: .}) | from_entries) as $by_dir
	| reduce inputs as $line ({}; .[input_filename] += $line + "\n")
	| to_entries
	| map(
		(.key | capture("^(?<path>(?<dir>.*)/bookmarks/(?<stamp>[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{4})-(?<name>[^/]+))/metadata\\.json$")?) as $file
		| (.value | fromjson? | select((.made | type) == "object" and (.continued | type) == "array")) as $data
		| $by_dir[$file.dir] as $unit
		| $data.made + {
			path: $file.path, name: $file.name, stamp: $file.stamp, age: ($file.stamp | age),
			unit: $unit.path, ref: $unit.ref, continued: $data.continued
		})
	| sort_by(.at, .path) | reverse
	| (group_by([.uuid // .path, .unit]) | map({key: (max_by(.at, .path) | .path), value: true}) | from_entries) as $newest
	| map(.waiting = (.continued == [] and $newest[.path] == true))' "${files[@]}")
if [ -z "$bookmarks" ]; then
	stop "the bookmarks couldn't be read. Tell the user."
	exit 0
fi

self=$(this_session) || self=null
here_checkout=$(checkout)
sessions=$(say=: require_sesshin && sesshin list --liveness all --include-headless \
	--fields liveness 2>/dev/null | jq -ce '.result.sessions' 2>/dev/null) || sessions=null

# Set only where the choice depends on what sesshin knows.
note=

# load BOOKMARK WHY: prints it, and marks it as continued.
load() {
	local path made_in body
	path=$(jq -r .path <<<"$1")
	jq -r --arg why "$2" '"BOOKMARK: \(.name), \(.age), chosen because \($why).\nFile: \(.path)/bookmark.md"' <<<"$1"
	made_in=$(jq -r '.checkout // empty' <<<"$1")
	if [ -n "$made_in" ] && [ "$made_in" != "$here_checkout" ]; then
		printf 'Warning: it was made in %s, and this session is in %s.\n' "$made_in" "$here_checkout"
	fi
	jq -r '.continued | last // empty
		| "It has already been continued, last \(if .session then "by session #\(.session) " else "" end)at \(.at)."' <<<"$1"
	[ -z "$note" ] || printf '%s\n' "$note"
	body=$(cat "$path/bookmark.md")
	# Written beside it, then moved over it, so that a failure leaves it whole.
	if ! { event_here "$self" | jq --slurpfile data "$path/metadata.json" '. as $event | $data[0] | .continued += [$event]' \
		>"$path/metadata.json.new" && mv "$path/metadata.json.new" "$path/metadata.json"; } 2>/dev/null; then
		printf "Warning: the bookmark couldn't be marked as continued, so it may be offered again.\n"
	fi
	if [ "${#body}" -le "$limit" ]; then
		printf '\n%s\n' "$body"
	else
		printf '\n(Too long to print here, at %s characters. Read %s in full first.)\n' "${#body}" "$path/bookmark.md"
	fi
}

# The unit named, if one was: then only its bookmarks count.
named=
case $wanted in
*/*)
	while IFS= read -r bookmark; do
		path=$(jq -r .path <<<"$bookmark")
		if [ "$wanted" -ef "$path" ] || [ "$wanted" -ef "$path/bookmark.md" ]; then
			load "$bookmark" "its path was given"
			exit 0
		fi
	done < <(jq -c '.[]' <<<"$bookmarks")
	named=$(koan show "${wanted%/}" 2>/dev/null | jq -r '.result.folder.path // .result.task.folder.path // empty')
	[ -z "$named" ] || named=$(home_folder "$named" <<<"$folders" | jq -r '.path // empty')
	if [ -z "$named" ]; then
		stop "$wanted is neither a bookmark nor a folder in koan's tree. Tell the user; nothing was loaded."
		exit 0
	fi
	bookmarks=$(jq -c --arg unit "$named" 'map(select(.unit == $unit))' <<<"$bookmarks")
	if [ "$bookmarks" = '[]' ]; then
		stop "there are no bookmarks in $named. Tell the user; nothing was loaded."
		exit 0
	fi
	wanted=
	;;
esac

if [ "$sessions" = null ]; then
	note="sesshin isn't available, so this can't tell which session was cleared, or which are still live."
elif [ "$self" = null ]; then
	note="sesshin doesn't know this session, so this can't tell which session was cleared."
fi

unit=null
if [ -n "$named" ]; then
	unit=$(jq -n --arg unit "$named" '$unit')
elif where=$(koan where --here 2>/dev/null); then
	unit=$(jq -r '.result.folder.path // empty' <<<"$where")
	unit=$(home_folder "$unit" <<<"$folders" | jq '.path')
fi

# What to do: load the one item, choose among them, or, with none, nothing. "Here" is this
# checkout, or this directory's unit, or the unit named.
choice=$(jq -c --arg name "${wanted// /-}" --argjson unit "${unit:-null}" --arg checkout "$here_checkout" \
	--arg named "$named" --argjson self "$self" --slurpfile sessions <(printf '%s\n' "$sessions") '
	([($sessions[0] // [])[] | select(.liveness != "ended") | .session_id]) as $live
	| ($name | ascii_downcase) as $like
	| (if $named == "" then "here" else "in \($named)" end) as $where
	| map(.live = (.uuid as $uuid | $uuid != null and ($live | index($uuid) != null)))
	| . as $all
	| map(select(.checkout == $checkout or ($unit != null and .unit == $unit))) as $here
	| if $name != "" then
		def exact: map(select((.name | ascii_downcase) == $like));
		def partial: map(select(.name | ascii_downcase | contains($like)));
		first(($here | exact), ($all | exact), ($here | partial), ($all | partial), [] | select(length > 0)) // []
		# One session using a name again means its newest. Two sessions are two bookmarks.
		| group_by([.uuid // .path, .unit, (.name | ascii_downcase)]) | map(max_by(.at, .path)) | sort_by(.at, .path) | reverse
		| if length == 1 then {do: "load", why: "it is the one whose name matches \($name), in \(.[0].unit)"}
			elif length > 1 then {do: "choose", why: "several bookmarks match \($name)"}
			else {do: "stop"} end + {items: .}
	else
		# After /clear, the session before this one ran in the same process: the bookmark
		# those sessions made or continued last, and never one from before it.
		([$all[] as $bookmark | ($bookmark | ., .continued[])
			| select($self.pid != null and .pid == $self.pid
				and .pid_started_at == $self.pid_started_at and .uuid != $self.session_id)
			| {at, $bookmark}] | sort_by(.at) | last | .bookmark) as $last
		| ($here | map(select(.waiting))) as $near
		| ($all | map(select(.waiting))) as $far
		| (if $near != [] then $near else $far end) as $waiting
		| if $last.waiting then
				{do: "load", why: "session #\($last.session), earlier in this same Claude Code process, made it", items: [$last]}
			elif $last != null then
				{do: "choose", why: "\($last.name), the last bookmark this Claude Code process used, is no longer waiting to be continued", order: "That one first, then the newest", items: ([$last] + $waiting)}
			elif ($near | length) == 1 and ($near[0].live | not) then
				{do: "load", why: "it is the only one waiting to be continued \(if $named == "" then "in this checkout or its unit" else $where end)", items: $near}
			elif ($near | length) == 1 then
				{do: "choose", why: "the only bookmark waiting to be continued \($where) is from a session that is still live", items: $near}
			elif $near != [] then
				{do: "choose", why: "\($near | length) bookmarks \($where) are waiting to be continued", items: $near}
			elif $far != [] then
				{do: "choose", why: "nothing here is waiting to be continued, so these are the ones waiting elsewhere", items: $far}
			else
				{do: "choose", why: "no bookmark \(if $named == "" then "" else "\($where) " end)is waiting to be continued, so these are the latest", items: $all}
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
		| "CHOOSE: \(.why). \(.order // "Newest first")\(if $total > 10 then ", 10 of \($total)" else "" end).",
			(if $note == "" then empty else $note end),
			($items[] | "",
				"label: \(.label)",
				"description: \([.about // .ref, .age, (if .continued != [] then "already continued" else empty end),
					(if .live then "its session is still live" else empty end)] | join(" · "))",
				"path: \(.path)")' <<<"$choice"
	;;
*)
	stop "no bookmark's name matches $wanted. Tell the user; /shingi:continue with nothing after it finds one."
	;;
esac
