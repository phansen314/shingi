#!/usr/bin/env bash
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"

graph=$repo/recipes/graph/graph.sh

# graphs: the epic /EP's graphs folder.
graphs() {
	printf '%s/koan-root/tree/@EP/graphs' "$HOME"
}

# drawn N: the text of graph-N.dot.
drawn() {
	cat "$(graphs)/graph-$1.dot"
}

# first_task FOLDER: the ID of the first open task, not a gate, directly in FOLDER.
first_task() {
	koan task list "$1" --direct --fields gate --limit null | jq -r '[.result.tasks[] | select(.gate == null)][0].id'
}

# gate REF: the ID of a gate, such as /EP.start.
gate() {
	koan where "$1" | jq -r .result.id
}

# epic: /EP, holding the research unit /EP/R1 and the implementation unit /EP/B1.
epic() {
	"$uow" epic EP >/dev/null
	"$uow" research R1 --in /EP >/dev/null
	"$uow" implementation B1 --in /EP >/dev/null
}

test_case "draws the outermost unit, from a folder or a task inside it, numbering each drawing"
epic
run "$graph" /EP/B1/setup
exit_is 0
lacks 'NOT DONE'
has "Drew /EP in $(graphs)/graph-1"
run "$graph" "$(first_task /EP/R1)"
has "graph-2"
[ -f "$(graphs)/graph-2.dot" ] || fail "graph-2.dot is missing"
if command -v dot >/dev/null; then
	[ -s "$(graphs)/graph-2.png" ] || fail "graph-2.png is missing"
	has "graph-2.png"
fi

test_case "a unit is a dashed box, any other folder a solid one, at every depth"
epic
koan folder create /EP/B1/implementation/parser >/dev/null
"$graph" /EP >/dev/null
out=$(drawn 1)
has 'label="EP (epic)"; style=dashed;'
has 'label="B1 (implementation)"; style=dashed;'
has 'label="setup"; style=solid;'
has 'label="parser"; style=solid;'
equals "$(grep -c '^subgraph cluster_' <<<"$out")" 10

test_case "tasks are coloured by state, and gates are diamonds"
epic
koan complete "$(gate /EP.start)" "$(gate /EP/R1.start)" >/dev/null
scope=$(first_task /EP/R1)
koan complete "$scope" >/dev/null
investigate=$(first_task /EP/R1)
koan claim "$investigate" >/dev/null
setup_start=$(gate /EP/B1/setup.start)
"$graph" /EP >/dev/null
out=$(drawn 1)
has "t$scope [shape=\"box\" label=\"$scope: Scope R1\" style=\"rounded,filled\" fillcolor=\"#8fd18f\"];"
has "t$investigate [shape=\"box\" label=\"$investigate: Investigate R1\" style=\"rounded,filled\" fillcolor=\"lightyellow\"];"
has "t$(gate /EP/B1.start) [shape=\"diamond\""
has "t$(gate /EP/B1.start) [shape=\"diamond\" label=\"$(gate /EP/B1.start)\" fontsize=\"8\" width=\"0.3\" height=\"0.3\" color=\"#2e9e2e\" penwidth=\"2\"];"
has "t$setup_start [shape=\"diamond\" label=\"$setup_start\" fontsize=\"8\" width=\"0.3\" height=\"0.3\" fontcolor=\"gray50\" color=\"gray60\"];"
has "t$(gate /EP.start) -> t$(gate /EP/R1.start);"

test_case "a finished unit is one green dashed node, meeting the edges of what it held"
epic
koan block /EP/B1.start --blocked-by /EP/R1 >/dev/null
koan complete "$(gate /EP.start)" "$(gate /EP/R1.start)" >/dev/null
for _ in 1 2 3; do
	koan complete "$(first_task /EP/R1)" >/dev/null
done
koan complete "$(gate /EP/R1.done)" >/dev/null
r1=$(koan show /EP/R1 | jq -r .result.folder.id)
"$graph" /EP >/dev/null
out=$(drawn 1)
has "f$r1 [shape=box style=\"filled,dashed\" fillcolor=\"#8fd18f\" label=\"$r1: R1 (research)\"];"
lacks "cluster_$r1 "
has "t$(gate /EP.start) -> f$r1;"
has "f$r1 -> t$(gate /EP/B1.start);"
lacks "f$r1 -> f$r1"

test_case "--hide-complete leaves out complete tasks and their edges, keeping gates and finished folders"
epic
"$uow" research R2 --in /EP >/dev/null
koan complete "$(gate /EP.start)" "$(gate /EP/R1.start)" "$(gate /EP/R2.start)" >/dev/null
for _ in 1 2 3; do
	koan complete "$(first_task /EP/R2)" >/dev/null
done
koan complete "$(gate /EP/R2.done)" >/dev/null
scope=$(first_task /EP/R1)
koan complete "$scope" >/dev/null
investigate=$(first_task /EP/R1)
r2=$(koan show /EP/R2 | jq -r .result.folder.id)
run "$graph" --hide-complete /EP
exit_is 0
out=$(drawn 1)
lacks "t$scope "
lacks "t$scope ->"
has "t$investigate [shape=\"box\""
has "t$(gate /EP/R1.start) [shape=\"diamond\""
has 'label="R1 (research) · 1 complete hidden";'
has "f$r2 [shape=box"
run "$graph" /EP
out=$(drawn 2)
has "t$scope [shape=\"box\""
has 'label="R1 (research)";'

test_case "a finished folder that isn't a unit is a green solid node"
epic
koan folder create /EP/B1/setup/spike >/dev/null
spike_task=$(koan task create "Try it" --folder /EP/B1/setup/spike --join /EP/B1/setup/spike | jq -r .result.id)
koan complete "$(gate /EP/B1/setup/spike.start)" "$spike_task" "$(gate /EP/B1/setup/spike.done)" >/dev/null
spike=$(koan show /EP/B1/setup/spike | jq -r .result.folder.id)
"$graph" /EP >/dev/null
out=$(drawn 1)
has "f$spike [shape=box style=filled fillcolor=\"#8fd18f\" label=\"$spike: spike\"];"

test_case "edges out of the unit end at grey stubs"
epic
loose=$(new_task "Sign the contract")
koan block /EP.start --blocked-by "$loose" >/dev/null
"$graph" /EP >/dev/null
out=$(drawn 1)
has "x$loose [shape=box style=\"rounded,dashed\" color=gray60 fontcolor=gray50 label=\"$loose: Sign the contract\"];"
has "x$loose -> t$(gate /EP.start);"

test_case "labels are escaped for dot, and long titles cut short"
"$uow" epic EP >/dev/null
id=$(new_task 'Say "hi" to the \ backslash, and then keep going a while' --folder /EP)
"$graph" /EP >/dev/null
out=$(drawn 1)
has "label=\"$id: Say \\\"hi\\\" to the \\\\ backslash, and then k…\""

test_case "without dot, the .dot is written and the output says why there's no PNG"
"$uow" epic EP >/dev/null
only_tools koan jq find sed sort tail mkdir
run "$graph" /EP
exit_is 0
lacks 'NOT DONE'
has "dot isn't on PATH, so there's no PNG"
[ -f "$(graphs)/graph-1.dot" ] || fail "graph-1.dot is missing"
[ ! -e "$(graphs)/graph-1.png" ] || fail "graph-1.png shouldn't exist"

test_case "refuses what isn't in a unit, and draws nothing"
koan folder create /plain >/dev/null
loose=$(new_task loose)
for what in /nope /plain "$loose"; do
	run "$graph" "$what"
	stopped
done
[ ! -e "$HOME/koan-root/tree/@plain/graphs" ] || fail "a refusal made graphs/"

test_case "bad usage exits 2"
run "$graph"
exit_is 2
run "$graph" /a /b
exit_is 2
run "$graph" --nope /EP
exit_is 2

finish
