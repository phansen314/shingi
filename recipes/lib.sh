# shellcheck shell=bash
# Shared by the recipes: refusals, version checks, units, sessions, bookmarks, task
# IDs. Sourced, never run.

# refuse MESSAGE: the first line of everything a skill must not start work on.
refuse() {
	printf "DON'T START: %s\n" "$1"
}

# stop MESSAGE: the first line when a recipe that starts no work couldn't do its job.
stop() {
	printf 'NOT DONE: %s\n' "$1"
}

# usage TEXT: bad usage is the one thing that exits non-zero (recipes-spec.md, principle 6).
usage() {
	printf 'usage: %s\n' "$1" >&2
	exit 2
}

# version_at_least HAVE WANT: true when HAVE is WANT or later. A version that
# isn't numeric, such as a development build's, counts as new enough.
version_at_least() {
	local have=${1#v} want=${2#v} h1 h2 h3 w1 w2 w3
	have=${have%%-*}
	case $have in
	[0-9]*.[0-9]*.[0-9]*) ;;
	*) return 0 ;;
	esac
	case $have in
	*[!0-9.]*) return 0 ;;
	esac
	# _ takes any fourth part, which would otherwise make h3 non-numeric.
	IFS=. read -r h1 h2 h3 _ <<<"$have"
	IFS=. read -r w1 w2 w3 _ <<<"$want"
	[ "$h1" -gt "$w1" ] && return 0
	[ "$h1" -lt "$w1" ] && return 1
	[ "$h2" -gt "$w2" ] && return 0
	[ "$h2" -lt "$w2" ] && return 1
	[ "$h3" -ge "$w3" ]
}

# require_koan: true when jq and a new enough koan are here; else prints what isn't,
# through refuse, or through the function a recipe that starts no work names in $say.
require_koan() {
	local version
	if ! command -v jq >/dev/null; then
		"${say:-refuse}" "jq isn't on PATH. Tell the user to install it."
		return 1
	fi
	if ! command -v koan >/dev/null; then
		"${say:-refuse}" "koan isn't on PATH. Tell the user to install v0.14.0 or later."
		return 1
	fi
	version=$(koan version 2>/dev/null | jq -r '.result.version // empty' 2>/dev/null)
	if [ -z "$version" ]; then
		"${say:-refuse}" "koan version didn't report a version. Tell the user."
		return 1
	fi
	if ! version_at_least "$version" 0.14.0; then
		"${say:-refuse}" "this needs koan v0.14.0 or later, and found $version. Tell the user."
		return 1
	fi
}

# require_sesshin: true when a new enough sesshin is here; else prints what isn't.
# Call it after require_koan, which checks jq.
require_sesshin() {
	local version
	if ! command -v sesshin >/dev/null; then
		"${say:-refuse}" "sesshin isn't on PATH. Tell the user to install v1.2.0 or later."
		return 1
	fi
	version=$(sesshin version 2>/dev/null | jq -r '.result.version // empty' 2>/dev/null)
	if [ -z "$version" ]; then
		"${say:-refuse}" "sesshin version didn't report a version. Tell the user."
		return 1
	fi
	if ! version_at_least "$version" 1.2.0; then
		"${say:-refuse}" "this needs sesshin v1.2.0 or later, and found $version. Tell the user."
		return 1
	fi
}

# home_folder PATH: the folder whose bookmarks/ a folder uses, as JSON, from koan folder
# list's envelope on standard input: the nearest one at or above PATH that's marked as a
# unit of work, or else PATH's own.
home_folder() {
	jq -c --arg path "$1" '
		[.result.folders[] | .path as $p | select($path == $p or ($path | startswith($p + "/")))]
		| sort_by(.path | length)
		| (map(select(.extra.shingi.uow != null)) | last) // last'
}

# this_session: prints sesshin's record of the session this runs in, on one line; false,
# printing nothing, without sesshin or outside a session. Call it after require_koan.
this_session() {
	local shown
	say=: require_sesshin || return 1
	shown=$(sesshin show self 2>/dev/null) || return 1
	jq -ce '.result.session | select(.id and .session_id)' 2>/dev/null <<<"$shown"
}

# checkout: the git checkout the working directory is in, or else the directory itself.
checkout() {
	git rev-parse --show-toplevel 2>/dev/null || pwd -P
}

# event_here SESSION [ABOUT]: what a bookmark's metadata.json records when it's made or
# continued, as JSON: when, where, and by which session and Claude Code process. SESSION is
# what this_session printed, or null. ABOUT is the folder or task a made bookmark is about.
event_here() {
	jq -n --argjson self "$1" --arg about "${2:-}" \
		--arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg checkout "$(checkout)" '
		{at: $at}
		+ (if $self == null then {} else
			{session: $self.id, uuid: $self.session_id, pid: $self.pid, pid_started_at: $self.pid_started_at} end)
		+ {checkout: $checkout}
		+ (if $about == "" then {} else {about: $about} end)'
}

# list_bookmarks FOLDERS: every bookmark in koan's tree, newest first, as a JSON array.
# FOLDERS is koan folder list's envelope, with path, ref and dir. Each is read from its
# directory's name and its metadata.json. A directory whose metadata.json isn't as
# bookmark.sh wrote it is skipped.
#
# It's waiting when it hasn't been continued, and its session made no newer one in the unit.
list_bookmarks() {
	local dir file data
	# Each file is read on its own, so that one cut short can't spoil the next. The two
	# separators can't appear in JSON.
	while IFS= read -r dir; do
		for file in "$dir"/bookmarks/*/metadata.json; do
			[ -f "$file" ] && [ -r "$file" ] || continue
			IFS= read -r -d '' data <"$file"
			printf '%s\037%s\036' "$file" "$data"
		done
	done < <(jq -r '.result.folders[].dir // empty' <<<"$1") |
		jq -Rsc --slurpfile folders <(printf '%s\n' "$1") '
			($folders[0].result.folders | map({key: .dir, value: .}) | from_entries) as $by_dir
			| split("\u001e")[:-1]
			| map(
				split("\u001f") as [$path, $text]
				| ($path | capture("^(?<path>(?<dir>.*)/bookmarks/(?<stamp>[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{4})-(?<name>[^/]+))/metadata\\.json$")?) as $file
				| ($text | fromjson? | select((.made | type) == "object" and (.continued | type) == "array")) as $data
				| $by_dir[$file.dir] as $unit
				| {
					path: $file.path, name: $file.name, stamp: $file.stamp, unit: $unit.path, ref: $unit.ref,
					about: $data.made.about, made: $data.made, continued: $data.continued
				})
			| sort_by(.made.at, .path) | reverse
			| (group_by([.made.uuid // .path, .unit]) | map({key: (max_by(.made.at, .path) | .path), value: true}) | from_entries) as $newest
			| map(.waiting = (.continued == [] and $newest[.path] == true))'
}

# task_id WORD: prints the ID in 42 or @42; false for anything else.
task_id() {
	local id=${1#@}
	case $id in
	'' | *[!0-9]*) return 1 ;;
	esac
	printf '%s' "$id"
}

# claim_here ID: true when this session holds the task's claim, just made, or made
# earlier under its SESSHIN_JOB, as dispatch does; else prints why, and koan's envelope.
claim_here() {
	local id=$1 extra claimed holder
	extra=$(jq -nc --arg job "${SESSHIN_JOB:-}" \
		'{shingi: ({by: "claude"} + (if $job == "" then {} else {job: $job} end))}')
	if claimed=$(koan claim "$id" --extra "$extra" 2>/dev/null); then
		return 0
	fi
	case $(jq -r '[.error.kind, .error.rule] | join("/")' 2>/dev/null <<<"$claimed") in
	conflict/claimed)
		holder=$(koan show "$id" 2>/dev/null | jq -r '.result.task.claim.extra.shingi.job // empty' 2>/dev/null)
		if [ -n "${SESSHIN_JOB:-}" ] && [ "$holder" = "$SESSHIN_JOB" ]; then
			return 0
		fi
		"${say:-refuse}" "@$id is already claimed. Tell the user; if it's this session's, /shingi:claim $id --start starts work on it."
		;;
	conflict/already-complete)
		"${say:-refuse}" "@$id is complete. It needs reopening first, if the user wants it worked on."
		;;
	*)
		"${say:-refuse}" "@$id wasn't claimed. Tell the user, quoting koan's message."
		;;
	esac
	printf '%s\n' "$claimed"
	return 1
}
