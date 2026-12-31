#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

# frontier_of FOLDER: the refs of what's ready under FOLDER, space-separated.
frontier_of() {
	koan frontier "$1" --fields ref | jq -r '[.result.tasks[].ref | sub("^@[0-9]+ "; "")] | join(" ")'
}

frontier() {
	frontier_of /ABC-123
}

# complete_ref REF: completes the task or gate that REF names.
complete_ref() {
	koan complete "$(koan where "$1" | jq -r .result.id)" >/dev/null
}

# notes_of ID: the text of a task's notes.
notes_of() {
	cat "$(koan show "$1" | jq -r .result.task.notes_path)"
}

# own_task FOLDER TITLE: the ID of the task with that title in FOLDER.
own_task() {
	koan task list "$1" --direct --state open,complete --fields title --limit null |
		jq -r --arg title "$2" '.result.tasks[] | select(.title == $title) | .id'
}

# listed_by ID PHASE: what the command in a task's notes that lists PHASE prints,
# run as written.
listed_by() {
	local command
	command=$(notes_of "$1" | sed -n "s/^ *\(koan task list [^ ]*\/$2 .*\)\$/\1/p")
	[ -n "$command" ] || fail "no command listing $2 in the notes of @$1"
	bash -c "$command"
}

# phase_task PHASE: the ID of the phase's own task.
phase_task() {
	koan task list "/ABC-123/$1" --direct --fields gate --limit null | jq -r '[.result.tasks[] | select(.gate == null)][0].id'
}

test_case "makes the folder, the phases and a task in each"
run "$uow" implementation ABC-123 Fix the login bug
exit_is 0
lacks 'NOT DONE'
has 'Scaffolded /ABC-123, a unit of type implementation: Fix the login bug'
equals "$(koan show /ABC-123 | jq -r .result.folder.title)" 'Fix the login bug'
equals "$(koan show /ABC-123 | jq -c .result.folder.extra)" '{"shingi":{"uow":{"type":"implementation","v":2}}}'
equals "$(koan show /ABC-123/setup | jq -c .result.folder.extra)" '{}'
for phase in setup research spec implementation review cleanup; do
	koan show "/ABC-123/$phase" >/dev/null || fail "no folder for $phase"
done
equals "$(koan show "$(phase_task setup)" | jq -r .result.task.title)" 'Set up ABC-123'
equals "$(koan show "$(phase_task research)" | jq -r .result.task.title)" 'Research ABC-123'
equals "$(koan show "$(phase_task spec)" | jq -r .result.task.title)" 'Spec ABC-123'
equals "$(koan show "$(phase_task implementation)" | jq -r .result.task.title)" 'Implement ABC-123'
equals "$(koan show "$(phase_task review)" | jq -r .result.task.title)" 'Review ABC-123'
equals "$(koan show "$(phase_task cleanup)" | jq -r .result.task.title)" 'Clean up ABC-123'
has "@$(phase_task setup)  Set up ABC-123"
has "@$(phase_task cleanup)  Clean up ABC-123"
has '/ABC-123/setup.start'
has 'a gate to complete'

test_case "only the setup task's notes say how to make the worktree"
"$uow" implementation ABC-123 >/dev/null
out=$(notes_of "$(phase_task setup)")
has '/shingi:worktree /ABC-123'
has '.claude/worktrees/ABC-123'
for phase in research spec implementation review cleanup; do
	out=$(notes_of "$(phase_task "$phase")")
	[ -n "$out" ] || fail "no notes for $phase"
	lacks '/shingi:worktree'
done

test_case "each phase task's notes say what the phase is for"
"$uow" implementation ABC-123 >/dev/null
out=$(notes_of "$(phase_task research)")
has 'Findings, not decisions'
has "keep it outside the unit's worktree"
has 'Nothing to learn'
out=$(notes_of "$(phase_task spec)")
has 'Read the research findings first'
has 'The user makes the decisions'
has 'spike task'
has 'the question to answer'
has "kept outside the unit's worktree"
has 'record the findings there'
for heading in 'What changes' 'What must not change' 'Decisions and why' 'Open questions' "How we'll know it works"; do
	has "## $heading"
done
out=$(notes_of "$(phase_task implementation)")
has 'Read the spec first, and build only what it says'
has "Write tests from \"How we'll know it works\" before the code"
has 'Make the docs changes the spec names'
has 'stop and report the gap'
out=$(notes_of "$(phase_task review)")
has 'against the spec, not only for code quality'
has "## Behaviour the spec doesn't have"
has '## Spec statements with no test'
has '## Decisions made during the build that should go back into the spec'
has 'Clean up reads only the spec'
out=$(notes_of "$(phase_task cleanup)")
has 'lasting decisions reached'
has 'Remove any PoC leftovers'

test_case "the notes' commands find the spec and the findings, in and out of an epic"
"$uow" implementation ABC-123 >/dev/null
"$uow" epic PAY-1 >/dev/null
"$uow" implementation ABC-123 --in /PAY-1 >/dev/null
for unit in /ABC-123 /PAY-1/ABC-123; do
	spec=$(own_task "$unit/spec" 'Spec ABC-123')
	research=$(own_task "$unit/research" 'Research ABC-123')
	spike=$(new_task 'Try the other gateway' --folder "$unit/spec" --join "$unit/spec" --blocks "$spec" --notes 'Which gateway?')
	equals "$(koan show "$spec" | jq -c --argjson spike "$spike" '[.result.task.blocked_by[].id] | index($spike) != null')" true
	late=$(new_task 'Read the logs' --folder "$unit/research" --join "$unit/research")
	for state in open complete; do
		if [ "$state" = complete ]; then
			koan complete "$research" "$late" "$spike" "$spec" >/dev/null
		fi
		equals "$(koan show "$spec" | jq -r .result.task.state)" "$state"
		for reader in "implementation:Implement" "review:Review" "cleanup:Clean up"; do
			id=$(own_task "$unit/${reader%%:*}" "${reader#*:} ABC-123")
			out=$(notes_of "$id")
			has 'titled "Spec ABC-123"'
			equals "$(listed_by "$id" spec | jq -r '.result.tasks[] | select(.title == "Spec ABC-123") | .notes_path')" \
				"$(koan show "$spec" | jq -r .result.task.notes_path)"
		done
		equals "$(listed_by "$spec" research | jq -c '[.result.tasks[] | select(.gate == null) | .id] | sort')" "[$research,$late]"
		equals "$(listed_by "$spec" spec | jq -c '[.result.tasks[] | select(.gate == null) | .id] | sort')" "[$spec,$spike]"
	done
done

test_case "the notes name the gates to hold by the unit's path, in and out of an epic"
"$uow" implementation ABC-123 >/dev/null
"$uow" epic PAY-1 >/dev/null
"$uow" implementation ABC-123 --in /PAY-1 >/dev/null
for unit in /ABC-123 /PAY-1/ABC-123; do
	out=$(notes_of "$(own_task "$unit/spec" 'Spec ABC-123')")
	has "the user must read this spec before anyone completes $unit/implementation.start"
	koan where "$unit/implementation.start" >/dev/null || fail "no gate $unit/implementation.start"
	out=$(notes_of "$(own_task "$unit/review" 'Review ABC-123')")
	has "updates the spec before completing $unit/review.done"
	koan where "$unit/review.done" >/dev/null || fail "no gate $unit/review.done"
done

test_case "the title is optional, and may hold shell characters"
run "$uow" implementation ABC-1
exit_is 0
equals "$(koan show /ABC-1 | jq -r .result.folder.title)" null
run "$uow" implementation ABC-2 "it's \$HOME"
exit_is 0
equals "$(koan show /ABC-2 | jq -r .result.folder.title)" "it's \$HOME"

test_case "completes nothing, and the phases open one at a time, in order"
"$uow" implementation ABC-123 >/dev/null
equals "$(koan task list /ABC-123 --state complete --limit 1 --fields id | jq -r .result.total)" 0
for phase in setup research spec implementation review cleanup; do
	equals "$(frontier)" "(/ABC-123/$phase.start)"
	complete_ref "/ABC-123/$phase.start"
	equals "$(frontier)" "(/ABC-123/$phase)"
	koan complete "$(phase_task "$phase")" >/dev/null
	equals "$(frontier)" "(/ABC-123/$phase.done)"
	complete_ref "/ABC-123/$phase.done"
done
equals "$(frontier)" ""
equals "$(koan show /ABC-123 | jq -r .result.folder.finished)" true

test_case "a task joined later waits in the phase's order"
"$uow" implementation ABC-123 >/dev/null
late=$(new_task 'Read the logs' --folder /ABC-123/research --join /ABC-123/research)
equals "$(koan show "$late" | jq -r .result.task.readiness)" blocked
equals "$(frontier)" "(/ABC-123/setup.start)"

test_case "an existing folder refuses, and changes nothing"
"$uow" implementation ABC-123 >/dev/null
before=$(koan task list /ABC-123 --limit 1 --fields id | jq -r .result.total)
run "$uow" implementation ABC-123
stopped
has '"rule":"exists"'
equals "$(koan task list /ABC-123 --limit 1 --fields id | jq -r .result.total)" "$before"

test_case "a key that can't name one folder refuses, and makes nothing"
for key in A/B ../x 'a b' a.start ''; do
	run "$uow" implementation "$key"
	stopped
done
equals "$(koan folder list --limit 1 --fields id | jq -r .result.total)" 0
equals "$(koan task list --limit 1 --fields id | jq -r .result.total)" 0

test_case "a title koan refuses makes nothing"
run "$uow" implementation ABC-123 "$(printf 'one\ntwo')"
stopped
has '"ok":false'
equals "$(koan folder list --limit 1 --fields id | jq -r .result.total)" 0

test_case "a refused edge says what's left, and keeps what was made"
mkdir -p "$scratch/refuse"
real_koan=$(command -v koan)
cat >"$scratch/refuse/koan" <<EOF
#!/usr/bin/env bash
if [ "\$1" = block ]; then
	printf '%s\n' '{"ok":false,"error":{"kind":"busy","message":"held"},"warnings":[]}'
	exit 1
fi
exec "$real_koan" "\$@"
EOF
chmod +x "$scratch/refuse/koan"
PATH=$scratch/refuse:$PATH run "$uow" implementation ABC-123
stopped
has "research doesn't wait on setup"
has '"kind":"busy"'
koan show /ABC-123 >/dev/null || fail "the folder should stay"

test_case "research: three tasks in the unit's folder, one after another"
run "$uow" research R-1 Why is it slow
exit_is 0
lacks 'NOT DONE'
equals "$(koan show /R-1 | jq -c .result.folder.extra)" '{"shingi":{"uow":{"type":"research","v":1}}}'
equals "$(koan folder list /R-1 --limit 1 --fields id | jq -r .result.total)" 0
equals "$(koan task list /R-1 --fields gate,title --limit null | jq -r '[.result.tasks[] | select(.gate == null) | .title] | join(",")')" 'Scope R-1,Investigate R-1,Write up R-1'
for step in Scope Investigate 'Write up'; do
	ready=$(koan frontier /R-1 --fields title | jq -r '[.result.tasks[].title] | join(",")')
	case $ready in
	Start) koan complete /R-1.start >/dev/null ;;
	esac
	id=$(koan frontier /R-1 --fields title | jq -r '.result.tasks[0].id')
	equals "$(koan show "$id" | jq -r .result.task.title)" "$step R-1"
	koan complete "$id" >/dev/null
done
equals "$(frontier_of /R-1)" "(/R-1.done)"
out=$(cat "$(koan task list /R-1 --state open,complete --fields title,notes_path --limit null | jq -r '.result.tasks[] | select(.title == "Write up R-1") | .notes_path')")
has 'findings'

test_case "epic: a marked folder and nothing else"
run "$uow" epic BIG-1 Payments rework
exit_is 0
has 'Scaffolded /BIG-1, a unit of type epic: Payments rework'
has '--in /BIG-1'
equals "$(koan show /BIG-1 | jq -c .result.folder.extra)" '{"shingi":{"uow":{"type":"epic","v":1}}}'
equals "$(koan task list --limit 1 --fields id | jq -r .result.total)" 0

test_case "units in an epic wait on its start, and its done waits on them"
"$uow" epic BIG-1 >/dev/null
run "$uow" implementation ABC-1 --in /BIG-1 Fix login
exit_is 0
has 'Scaffolded /BIG-1/ABC-1, a unit of type implementation: Fix login'
has '/BIG-1.start'
"$uow" research R-1 --in "$(koan show /BIG-1 | jq -r .result.folder.id)" >/dev/null
koan show /BIG-1/R-1 >/dev/null || fail "--in should take the epic's ID too"
equals "$(frontier_of /BIG-1)" "(/BIG-1.start)"
complete_ref /BIG-1.start
equals "$(frontier_of /BIG-1)" "(/BIG-1/ABC-1.start) (/BIG-1/R-1.start)"
complete_ref /BIG-1/ABC-1.start
equals "$(frontier_of /BIG-1/ABC-1)" "(/BIG-1/ABC-1/setup.start)"
equals "$(koan show /BIG-1.done | jq -r '[.result.task.blocked_by[].ref | sub("^@[0-9]+ "; "")] | sort | join(" ")')" "(/BIG-1/ABC-1.done) (/BIG-1/R-1.done)"
equals "$(koan show /BIG-1/ABC-1.done | jq -r '.result.task.blocked_by | length')" 6

test_case "a unit added to an epic under way lists only its own gate as ready"
"$uow" epic BIG-1 >/dev/null
"$uow" research R-1 --in /BIG-1 >/dev/null
complete_ref /BIG-1.start
complete_ref /BIG-1/R-1.start
run "$uow" research R-2 --in /BIG-1
exit_is 0
has 'Ready now under /BIG-1/R-2'
has '(/BIG-1/R-2.start)'
lacks 'R-1'

test_case "a unit added to an epic not yet started lists the epic's gate as ready"
"$uow" epic BIG-1 >/dev/null
run "$uow" implementation ABC-1 --in /BIG-1
exit_is 0
has 'Ready now under /BIG-1,'
has '(/BIG-1.start)'
lacks 'ABC-1/setup.start'

test_case "a failed frontier says what's ready is unknown, not that nothing is"
shim=$scratch/shim$home_n
mkdir -p "$shim"
# shellcheck disable=SC2016 # the $1 and $@ are the shim's own
printf '#!/usr/bin/env bash\n[ "$1" = frontier ] && exit 1\nexec %q "$@"\n' "$(command -v koan)" >"$shim/koan"
chmod +x "$shim/koan"
PATH=$shim:$PATH run "$uow" research R-1
exit_is 0
has 'Scaffolded /R-1'
has 'koan frontier /R-1 failed'
lacks 'Nothing under'

test_case "an epic may hold an epic"
"$uow" epic BIG-1 >/dev/null
run "$uow" epic BIG-2 --in /BIG-1
exit_is 0
equals "$(koan show /BIG-1.done | jq -r '.result.task.blocked_by[0].ref | sub("^@[0-9]+ "; "")')" "(/BIG-1/BIG-2.done)"

test_case "--in refuses what isn't an epic, and makes nothing"
"$uow" implementation ABC-1 >/dev/null
koan folder create /plain >/dev/null
before=$(koan folder list --limit 1 --fields id | jq -r .result.total)
for where in /ABC-1 /plain /nope "$(new_task loose)"; do
	run "$uow" research R-1 --in "$where"
	stopped
done
equals "$(koan folder list --limit 1 --fields id | jq -r .result.total)" "$before"

test_case "after --, the title is taken whole, as the skills pass it"
"$uow" epic PAY-1 >/dev/null
run "$uow" research PAY-2 --in /PAY-1 -- "--in it's a 'gateway' spike"
exit_is 0
equals "$(koan show /PAY-1/PAY-2 | jq -r .result.folder.title)" "--in it's a 'gateway' spike"

test_case "an unknown type, or --in twice or bare, is bad usage"
for args in "bogus X" "story X" "research R-1 --in /a --in /b" "research R-1 --in"; do
	# shellcheck disable=SC2086 # split on purpose
	run "$uow" $args
	exit_is 2
done

test_case "koan missing"
only_tools jq
run "$uow" implementation ABC-123
stopped
has "koan isn't on PATH"

test_case "bad usage exits 2"
run "$uow"
exit_is 2

finish
