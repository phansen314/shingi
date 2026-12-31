---
name: continue
description: Go on from a bookmark that /shingi:bookmark wrote, usually right after /clear.
disable-model-invocation: true
argument-hint: [name, unit or path], or nothing after /clear
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/recipes/continue/continue.sh:*)
---
!`"${CLAUDE_PLUGIN_ROOT}/recipes/continue/continue.sh" $ARGUMENTS`

Go by how the output above begins:

- `BOOKMARK:` the bookmark follows. Compare it with how things are now: the branch and commit, any uncommitted changes, the state of the koan tasks it names, and anything under Waiting on. Look at git in the directory the bookmark names, with `git -C <directory>` if this session is somewhere else, or it will seem that things moved when they didn't. If that directory is gone, say so. Then tell the user which bookmark this is, how old it is and why it was chosen, any warning the script gave, what has moved, and where things stand. Stop there and wait for them: don't start on the next step. If the bookmark says this session is a worker or the coordinator, it is from now on: keep to what it says.
- `CHOOSE:` a list follows, in the order to show it, with a label, description and path for each bookmark. The choice is the user's: don't judge, reorder or recommend. Ask with AskUserQuestion, giving each bookmark as an option with its label and description exactly as printed: the first four at most, or, when there's only one, that one and "None of these". Say in the question why they're being asked, and, if there are more than four, the labels of the others listed, how many more there are if the list says it was cut short, and that they can type a name under "Other". Then run the script with the path of the one they picked, or whose label they typed, or else with the name they typed, and go by how its output begins, as here. If they want none, stop.

  ```sh
  "${CLAUDE_PLUGIN_ROOT}/recipes/continue/continue.sh" "<path or name>"
  ```
- `NOT DONE:` tell the user why, and stop.
