---
name: graph
description: Draw the koan task graph of a unit of work, as a Graphviz .dot and .png in the unit's graphs/ material, for the user to look at. Use when the user asks to see, draw or graph their koan tasks or a unit of work.
argument-hint: [--hide-complete] [folder or task], or say which work
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/recipes/graph/graph.sh:*), Bash(koan show:*), Bash(koan folder list:*)
---
The user wants a graph: `$ARGUMENTS`

Your job is to settle the script's one argument, then run it once. The script finds the outermost unit of work above what it's given, draws all of it, and writes the files; you write nothing yourself.

Settle the argument, from the arguments and the conversation:

- A folder or task they named, as a path or an ID. Anything inside the unit will do.
- Otherwise the task this session is working on, if it has one.
- Otherwise list the units with `koan folder list --limit null --fields path,extra`, and keep those marked `extra.shingi.uow` whose folder above isn't marked. If there's one, use it. If there are several, ask which, and wait.

Pass `--hide-complete` when they ask for it, or for only what's left, open or remaining work, or a graph without the finished tasks.

Then run:

```sh
"${CLAUDE_PLUGIN_ROOT}/recipes/graph/graph.sh" [--hide-complete] <folder or task>
```

Tell the user, in a sentence, the path of the PNG, or of the .dot when there's no PNG, and why. If the output begins with NOT DONE, tell them what it says. Don't describe the picture unless they ask; if they do, read the PNG.
