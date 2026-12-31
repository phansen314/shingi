---
name: continue
description: Go on from a bookmark that /shingi:bookmark wrote, usually right after /clear.
disable-model-invocation: true
argument-hint: [path], or nothing after /clear
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/recipes/continue/continue.sh:*)
---
!`"${CLAUDE_PLUGIN_ROOT}/recipes/continue/continue.sh" $ARGUMENTS`

Go by how the output above begins:

- `BOOKMARK:` the bookmark follows. Compare it with how things are now: the branch and commit, any uncommitted changes, the state of the koan task it names, and anything under Waiting on. Then tell the user which bookmark this is, how old it is and why it was chosen, any warning the script gave, what has moved, and where things stand. Stop there and wait for them: don't start on the next step. If the bookmark says this session is a worker, keep to those rules from now on.
- `NOT DONE:` tell the user why, and stop.
