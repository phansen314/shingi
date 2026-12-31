---
name: bookmark
description: Write down where this session is, as a bookmark file in the koan unit of work's bookmarks/ material, so that a fresh session can go on from it without rereading this one. Use when the user asks to bookmark this session or their place in the work, such as before a break or a meeting.
argument-hint: [folder or task] [name], or nothing
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/recipes/bookmark/bookmark.sh:*), Bash(koan where:*), Bash(koan folder list:*)
---
The user wants a bookmark of this session: `$ARGUMENTS`

They'll clear this session, and a fresh one will go on from the bookmark with nothing else to go by. The point is to save tokens, so write it from what you already know: don't read files or run checks for it.

Settle two things:

- **Folder or task**, as a path or an ID: the one they named, or else the task or unit this session is working on, or else the folder that `koan where --here` gives. If none fits, ask, and wait. Any folder or task in the unit will do, since the script finds the unit.
- **Name:** theirs, or else two to four words you choose for where the work is, such as `login-fix-review`. Letters, digits and hyphens only.

Then write the text, about a page at most, under these headings, leaving out any that would be empty:

- `## Goal`: what the user is after.
- `## Where things stand`: what's done, and what's half done. Say what you haven't verified.
- `## Next step`: the very next thing to do, exact enough to act on.
- `## Decisions`: what was settled and why, what was ruled out, and what the user asked for or corrected along the way.
- `## Waiting on`: a CI run, someone's review, a question the user hasn't answered.
- `## Where to look`: files with line numbers, koan tasks, branches, PRs, commands that matter.

Point to notes, specs and diffs rather than copying them. Leave out secrets, such as tokens and passwords. The script adds the time, folder, directory, branch and commit.

Run this once, from the directory you're working in:

```sh
"${CLAUDE_PLUGIN_ROOT}/recipes/bookmark/bookmark.sh" <folder or task> <name> <<'END-OF-BOOKMARK'
<the text>
END-OF-BOOKMARK
```

End your reply with the `Continue from the bookmark …` line it prints, exactly, in a code block of its own, for the user to copy. If the output begins with NOT DONE, do what it says instead. Then stop: don't go on with the work.
