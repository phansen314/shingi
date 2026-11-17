#!/usr/bin/env bash
# Draws the koan task graph of the outermost unit of work above a folder or task,
# as graph-<n>.dot and graph-<n>.png in that unit's graphs/ material.
# See README.md beside this file. Refusals exit 0 and begin NOT DONE.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=recipes/lib.sh
. "$here/../lib.sh"

text="graph.sh [--hide-complete] <folder or task>"
start=
hide=false
for arg in "$@"; do
	case $arg in
	--hide-complete) hide=true ;;
	-*) usage "$text" ;;
	*)
		[ -z "$start" ] || usage "$text"
		start=$arg
		;;
	esac
done
[ -n "$start" ] || usage "$text"

say=stop
require_koan || exit 0

if ! shown=$(koan show "$start" 2>/dev/null); then
	stop "koan has no folder or task $start. Tell the user; nothing was drawn."
	printf '%s\n' "$shown"
	exit 0
fi
path=$(jq -r '.result.folder.path // .result.task.folder.path // empty' <<<"$shown")
if [ -z "$path" ]; then
	stop "$start sits in koan's root, outside any unit of work. Tell the user; nothing was drawn."
	exit 0
fi

# The outermost folder above it, itself included, that's marked as a unit of work.
if ! folders=$(koan folder list --limit null --fields path,extra 2>/dev/null); then
	stop "koan couldn't list the folders. Tell the user, quoting koan's message."
	printf '%s\n' "$folders"
	exit 0
fi
scope=$(jq -r --arg path "$path" '
	[.result.folders[] | select(.extra.shingi.uow != null) | .path] as $units
	| ($path | split("/")[1:]) as $parts
	| [range(1; ($parts | length) + 1) | "/" + ($parts[0:.] | join("/"))]
	| map(select(. as $p | $units | index($p))) | first // empty' <<<"$folders")
if [ -z "$scope" ]; then
	stop "$path isn't inside a unit of work, so there's nothing to draw. Make one with /shingi:uow. Tell the user; nothing was drawn."
	exit 0
fi

if ! exported=$(koan export "$scope" 2>/dev/null) || ! jq -e '.result.folder' >/dev/null 2>&1 <<<"$exported"; then
	stop "koan couldn't export $scope. Tell the user, quoting koan's message."
	printf '%s\n' "$exported"
	exit 0
fi

# One box per folder, nested as the tree is: dashed for a unit of work, solid for
# any other folder, by the folder's own mark alone. A finished folder is one green
# node, and every edge into or out of what it holds meets that node. With
# --hide-complete, complete tasks and gates are left out, with their edges, and each
# box says how many tasks it hid; a finished folder still shows, as its one node.
dot_text=$(jq -r --argjson hide "$hide" '
	def q: @json;
	def shown: ($hide | not) or .gate != null or .state != "complete";
	def short: if length > 40 then .[0:39] + "…" else . end;
	def unit: .extra.shingi.uow.type // null;
	# koan calls a folder with no open tasks finished, an empty one too: only one
	# with work done in it collapses.
	def done: .finished and .complete > 0;

	.result as $r
	| ([$r.folder] + $r.folders | sort_by(.id)) as $folders
	| ($folders | map({key: .path, value: .id}) | from_entries) as $id_of
	| ($folders | map({key: (.id | tostring), value: .}) | from_entries) as $by_id
	| def parent($id): ($by_id[$id | tostring].path | sub("/[^/]+$"; "")) as $p | $id_of[$p];
	  def chain($id): if $id == null then [] else [$id] + chain(parent($id)) end;
	  # The outermost finished folder holding this one, if any.
	  def collapsed($id): chain($id) | map(select($by_id[tostring] | done)) | last;
	  def node($t):
		if $t.external then (if $t | shown then "x\($t.id)" else null end)
		else (collapsed($t.folder.id)) as $f
			| if $f != null then "f\($f)" elif $t | shown then "t\($t.id)" else null end
		end;
	  ($r.tasks | sort_by(.id)) as $tasks
	| ($tasks + ($r.external | map(. + {external: true})) | map({key: (.id | tostring), value: .}) | from_entries) as $task
	| def name_label: if unit == null then .name else "\(.name) (\(unit))" end;
	  def task_node:
		(if .gate != null then {shape: "diamond", label: "\(.id)", fontsize: "8", width: "0.3", height: "0.3", style: ""}
		 else {shape: "box", label: "\(.id): \(.title | short)", style: "rounded"} end) as $base
		| (if .state == "complete" then {style: ($base.style + ",filled" | ltrimstr(",")), fillcolor: "#8fd18f"}
		   elif .claim != null then {style: ($base.style + ",filled" | ltrimstr(",")), fillcolor: "lightyellow"}
		   elif .readiness == "ready" then {color: "#2e9e2e", penwidth: "2"}
		   else {fontcolor: "gray50", color: "gray60"} end) as $look
		| ($base + $look | del(.style | select(. == ""))) as $attrs
		| "t\(.id) [" + ($attrs | to_entries | map("\(.key)=\(.value | q)") | join(" ")) + "];";
	  def cluster($id):
		$by_id[$id | tostring] as $f
		| if $f | done then
			"f\($id) [shape=box style=" + (if ($f | unit) == null then "filled" else "\"filled,dashed\"" end)
			+ " fillcolor=\"#8fd18f\" label=" + ("\($id): " + ($f | name_label) | q) + "];"
		  else
			"subgraph cluster_\($id) {",
			([$tasks[] | select(.folder.id == $id and .gate == null and (shown | not))] | length) as $hidden
			| "label=" + ($f | name_label | if $hidden > 0 then . + " · \($hidden) complete hidden" else . end | q)
				+ "; style=" + (if ($f | unit) == null then "solid" else "dashed" end) + ";",
			($tasks[] | select(.folder.id == $id and shown) | task_node),
			($folders[] | select(parent(.id) == $id) | cluster(.id)),
			"}"
		  end;
	"digraph koan {",
	"rankdir=TB; fontname=\"Helvetica\"; fontsize=11;",
	"node [fontname=\"Helvetica\" fontsize=10]; edge [color=gray40];",
	cluster($r.folder.id),
	($r.external | sort_by(.id)[] | select(shown)
		| "x\(.id) [shape=box style=\"rounded,dashed\" color=gray60 fontcolor=gray50 label="
		+ ((if .gate != null then "\(.id): \(.folder.path).\(.gate)" else "\(.id): \(.title | short)" end) | q) + "];"),
	([$r.edges[] | [node($task[.blocker | tostring]), node($task[.task | tostring])]
		| select(.[0] != null and .[1] != null and .[0] != .[1])] | unique[] | "\(.[0]) -> \(.[1]);"),
	"}"' <<<"$exported")

dir=$(jq -r .result.folder.dir <<<"$exported")/graphs
mkdir -p "$dir"
last=$(find "$dir" -maxdepth 1 -name 'graph-*' 2>/dev/null | sed -n 's|.*/graph-\([0-9][0-9]*\)\.[a-z]*$|\1|p' | sort -n | tail -1)
n=$((${last:-0} + 1))
printf '%s\n' "$dot_text" >"$dir/graph-$n.dot"

if ! command -v dot >/dev/null; then
	printf 'Drew %s in %s/graph-%s.dot. dot isn'"'"'t on PATH, so there'"'"'s no PNG: install graphviz for one.\n' "$scope" "$dir" "$n"
	exit 0
fi
if ! drawn=$(dot -Tpng -o "$dir/graph-$n.png" "$dir/graph-$n.dot" 2>&1); then
	printf 'Drew %s in %s/graph-%s.dot, but dot couldn'"'"'t render it, so there'"'"'s no PNG. Tell the user, quoting dot'"'"'s message.\n%s\n' "$scope" "$dir" "$n" "$drawn"
	exit 0
fi
printf 'Drew %s in %s/graph-%s.png, from graph-%s.dot beside it.\n' "$scope" "$dir" "$n" "$n"
