# graph

Draw the koan task graph of a unit of work, for you to look at: a Graphviz `graph-<n>.dot`, and `graph-<n>.png` rendered from it, in a `graphs/` material folder in the unit's koan directory.

```sh
recipes/graph/graph.sh [--hide-complete] <folder or task>
/shingi:graph [--hide-complete] [folder or task]   # the skill, in Claude Code; a session may run it when you ask for a graph
```

Given any folder or task, it draws the **outermost** unit of work above it, itself included: the root epic, usually. So a coordinator and a worker in one of its units draw the same picture, and every drawing of it lands in the same `graphs/`, numbered one past the highest there, as one timeline. Something outside every unit is refused.

**What it draws:**

- **Every folder is a box,** nested as the tree is, at any depth. A folder marked `extra.shingi.uow` is a dashed box labelled with its name and type, and any other folder, phases included, a solid one labelled with its name. Only the folder's own mark decides.
- **A finished folder is one node,** filled green: dashed for a unit, solid for any other folder. Edges into anything it held, its start gate included, come into the node, and edges out of its done gate leave it. A folder with nothing done in it, such as a new empty one, isn't finished, though koan calls it so.
- **Tasks** are labelled `<id>: <title>`, cut at 40 characters. Complete is filled green, claimed and open light yellow, ready and unclaimed outlined green, and blocked in grey text.
- **Gates** are small diamonds labelled with their ID, coloured the same way.
- **The graph runs top to bottom,** so a box's start gate sits at its top and its done gate at its bottom.
- **`--hide-complete`** leaves out complete tasks and the edges that meet them, and each box's label says how many it hid, such as `research (research) · 5 complete hidden`. Gates stay, complete or not, so each box keeps its top and bottom, and a finished folder still shows as its one green node.
- **Edges** go from what's waited on to what waits. A task outside the unit at the other end of an edge is a grey dashed stub, labelled with its title, or its folder and gate.

**Needs:** koan v0.14.0 or later, and `jq`. Graphviz's `dot` for the PNG: without it, the `.dot` is still written, and the output says why there's no PNG.

**Reads:** the unit's `koan export`, and each folder's `extra.shingi.uow`. **Writes:** `graphs/graph-<n>.dot` and `graph-<n>.png` in the unit's directory, which koan keeps as the folder's material. Nothing in koan's database.

**Prints** where it wrote the PNG, or the `.dot` and why there's no PNG.

**Refuses**, with a first line beginning `NOT DONE:` and exit 0, when koan doesn't know what it's given, it sits outside every unit of work, or koan can't list or export. Nothing is drawn then. Bad usage exits 2.
