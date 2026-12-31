#!/usr/bin/env bash
# Scaffolds a unit of work in koan: a folder marked with its type, and the
# type's tasks, perhaps inside an epic. See README.md beside this file.
# Refusals exit 0 and begin NOT DONE.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=recipes/lib.sh
. "$here/../lib.sh"

synopsis="uow.sh <epic|implementation|research> <key> [--in <epic>] [title]"

[ $# -ge 2 ] || usage "$synopsis"
type=$1
key=$2
shift 2
case $type in
epic | implementation | research) ;;
*) usage "$synopsis" ;;
esac

# The title is built as a string, not an array: macOS's bash 3.2 splits ${a[*]}
# in an assignment, which would turn a line break into a space.
parent=
title=
while [ $# -gt 0 ]; do
	case $1 in
	--in)
		if [ $# -lt 2 ] || [ -n "$parent" ]; then
			usage "$synopsis"
		fi
		parent=$2
		shift 2
		;;
	--)
		shift
		for word; do
			title=${title:+$title }$word
		done
		break
		;;
	*)
		title=${title:+$title }$1
		shift
		;;
	esac
done

say=stop
require_koan || exit 0

# Checked here because a slash would make nested folders that koan accepts.
case $key in
'' | *[!A-Za-z0-9-]*)
	stop "the key $key can hold only letters, digits and hyphens, since it names a folder. Tell the user; nothing was made."
	exit 0
	;;
esac

if [ -n "$parent" ]; then
	if ! shown=$(koan show "$parent" 2>/dev/null) || [ "$(jq -r '.result.folder.path // empty' <<<"$shown")" = "" ]; then
		stop "$parent isn't a folder, so it can't hold the unit. Tell the user; nothing was made."
		printf '%s\n' "$shown"
		exit 0
	fi
	if [ "$(jq -r '.result.folder.extra.shingi.uow.type // empty' <<<"$shown")" != epic ]; then
		stop "$parent isn't an epic, so it can't hold the unit. Make one with /shingi:uow epic <key>. Tell the user; nothing was made."
		exit 0
	fi
	parent=$(jq -r .result.folder.path <<<"$shown")
fi
root=$parent/$key

# list_phase PHASE: the command that lists a phase's tasks. It uses the path,
# since the tasks' IDs aren't known until the batch is made.
list_phase() {
	printf 'koan task list %s/%s --direct --state open,complete --fields title,gate,notes_path --limit null' "$root" "$1"
}

# phase_notes PHASE: the starting notes of a phase's task; setup's are below.
# A function, since bash 3.2 misreads an apostrophe in a heredoc inside $(...).
phase_notes() {
	case $1 in
	research)
		cat <<EOF
Findings, not decisions: the spec phase decides.

A PoC answers one of the questions below, and stops when it's answered. Throw its code away: keep it outside the unit's worktree, and never commit it to the unit's branch or reuse it as the implementation.

## Questions

(What to find out. If there's nothing, write "Nothing to learn" and why.)

## Findings

(What was learned, with evidence.)

## Surprises

## Ruled out
EOF
		;;
	spec)
		cat <<EOF
Read the research findings first. This lists the research tasks; read the notes of each one whose gate is null:

    $(list_phase research)

Read the notes of any spike in this phase too. This lists them, along with this task and the gates:

    $(list_phase spec)

Then fill in the headings below. Two or three lines in all is enough for a trivial change.

- The user makes the decisions. List the options and open questions, and don't settle them alone.
- If a question needs a PoC, report it, so that the coordinator can add a spike task to this phase that blocks this one. Say what the spike's notes need: the question to answer, that the code is thrown away and kept outside the unit's worktree, and to record the findings there.
- Rules that outlive this unit belong in the code repo's own docs. Under What changes, name the docs that need changing.
- When you report, say that the user must read this spec before anyone completes $root/implementation.start.

## What changes

## What must not change

## Decisions and why

(Point each to its finding, if it has one.)

## Open questions

## How we'll know it works
EOF
		;;
	implementation)
		cat <<EOF
Read the spec first, and build only what it says. It's in the notes of the task titled "Spec $key":

    $(list_phase spec)

- Write tests from "How we'll know it works" before the code.
- Make the docs changes the spec names, so that review covers them.
- If the spec is silent or wrong, stop and report the gap. Don't invent behaviour.
EOF
		;;
	review)
		cat <<EOF
Check the change, docs included, against the spec, not only for code quality. The spec is in the notes of the task titled "Spec $key":

    $(list_phase spec)

## Behaviour the spec doesn't have

## Spec statements with no test

## Decisions made during the build that should go back into the spec

(Report these, so that the coordinator or the user updates the spec before completing $root/review.done. Clean up reads only the spec, so anything left out of it is lost.)

## Other problems
EOF
		;;
	cleanup)
		cat <<EOF
- Check that the spec's lasting decisions reached the code repo's docs, and report any that didn't. The spec is in the notes of the task titled "Spec $key":

      $(list_phase spec)

- Remove any PoC leftovers.

## Follow-ups for the coordinator
EOF
		;;
	esac
}

# jq's output is built apart from the batch, so that a failure here can't look like koan's.
input=$(jq -n --arg type "$type" --arg root "$root" --arg key "$key" --arg title "$title" --arg parent "$parent" \
	--arg research "$(phase_notes research)" --arg spec "$(phase_notes spec)" --arg implementation "$(phase_notes implementation)" \
	--arg review "$(phase_notes review)" --arg cleanup "$(phase_notes cleanup)" '
	def nested: if $parent == "" then {} else {join: [$parent]} end;
	({path: $root, extra: {shingi: {uow: {type: $type, v: (if $type == "implementation" then 2 else 1 end)}}}}
		+ (if $title == "" then {} else {title: $title} end) + nested) as $unit
	| if $type == "epic" then
		{folders: [$unit], tasks: []}
	elif $type == "research" then
		{folders: [$unit], folder: $root, join: [$root], tasks: [
			{label: "$scope", title: "Scope \($key)"},
			{label: "$investigate", title: "Investigate \($key)", blocked_by: ["$scope"]},
			{title: "Write up \($key)", blocked_by: ["$investigate"],
				notes: "Write the findings in this task'"'"'s notes, for the coordinator or the user to read.\n"}]}
	else
		[
			["setup", "Set up", "Make the worktree for this unit. The coordinator session or the user runs /shingi:worktree \($root) from the repository, which makes the branch \($key) in .claude/worktrees/\($key) and binds it to \($root). A worker can'"'"'t do this, since it changes nothing in koan: report that it needs doing."],
			["research", "Research", $research],
			["spec", "Spec", $spec],
			["implementation", "Implement", $implementation],
			["review", "Review", $review],
			["cleanup", "Clean up", $cleanup]
		]
		| map({path: "\($root)/\(.[0])", verb: .[1], notes: "\(.[2])\n"}) as $phases
		| {
			folders: ([$unit] + ($phases | map({path} + (if $parent == "" then {} else {join: [$root]} end)))),
			tasks: ($phases | map({title: "\(.verb) \($key)", folder: .path, join: [.path], notes}))
		}
	end')

if ! made=$(koan batch -i - 2>/dev/null <<<"$input"); then
	if jq -e '.ok == false' >/dev/null 2>&1 <<<"$made"; then
		stop "koan refused the scaffold, so nothing was made. Tell the user, quoting koan's message."
	else
		stop "koan's outcome is unknown. Run koan show $root before trying again, and tell the user."
	fi
	printf '%s\n' "$made"
	exit 0
fi

# A batch can't make an edge between gates, so these follow it, one by one.
if [ "$type" = implementation ]; then
	previous=
	for phase in $(jq -r '.tasks[].folder | split("/")[-1]' <<<"$input"); do
		if [ -n "$previous" ] && ! blocked=$(koan block "$root/$phase.start" --blocked-by "$root/$previous" 2>/dev/null); then
			stop "$root and its tasks were made, but $phase doesn't wait on $previous, nor any later phase on the one before it. Tell the user, quoting koan's message: running this again won't fix it, since the folder now exists."
			printf '%s\n' "$blocked"
			exit 0
		fi
		previous=$phase
	done
fi

printf 'Scaffolded %s, a unit of type %s' "$root" "$type"
[ -z "$title" ] || printf ': %s' "$title"
printf '\n'

if [ "$type" = epic ]; then
	printf '\nAdd units to it with /shingi:uow <type> <key> --in %s. They run side by side, unless one is made to wait on another with koan block.\n' "$root"
	exit 0
fi

printf '\n'
jq -r --argjson made "$made" '[.tasks, $made.result.tasks_made] | transpose[] | "@\(.[1])  \(.[0].title)"' <<<"$input"

# ready_under SCOPE: prints what's ready under SCOPE, one per line, or says koan
# couldn't tell and is false.
ready_under() {
	local frontier
	if frontier=$(koan frontier "$1" --fields ref,title 2>/dev/null) &&
		jq -er '.result.tasks | map("\(.ref) \(.title)") | join("\n")' <<<"$frontier" 2>/dev/null; then
		return 0
	fi
	printf '\nkoan frontier %s failed, so what is ready now is unknown. Run it to see.\n' "$1"
	return 1
}

# Only the unit's own gates, since an epic under way has other units' work ready.
# Nothing ready under the unit, in an epic, means the epic hasn't started: then
# what's ready under the epic is its gate, since its units all wait on it.
scope=$root
ready=$(ready_under "$scope") || { printf '%s\n' "$ready"; exit 0; }
if [ -z "$ready" ] && [ -n "$parent" ]; then
	scope=$parent
	ready=$(ready_under "$scope") || { printf '%s\n' "$ready"; exit 0; }
fi
if [ -n "$ready" ]; then
	printf '\nReady now under %s, a gate to complete when that work should begin, not a task to claim:\n%s\n' "$scope" "$ready"
else
	printf '\nNothing under %s is ready yet: it waits on work outside it.\n' "$scope"
fi
