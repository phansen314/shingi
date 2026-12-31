---
name: bookmark
description: Write down where this session is, as a bookmark in the koan unit of work's bookmarks/ material, so that a fresh session can go on from it without rereading this one. Use when the user asks to bookmark this session or their place in the work, such as before a break or a meeting.
argument-hint: [folder or task] [name], or nothing
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/recipes/bookmark/bookmark.sh:*), Bash(koan where:*), Bash(koan folder list:*)
---
The user wants a bookmark of this session: `$ARGUMENTS`

They'll clear this session, and a fresh one will go on from the bookmark with nothing else to go by. The point is to save tokens, so write it from what you already know: don't read files or run checks for it.

Settle two things:

- **Folder or task**, as a path or an ID: the one they named, or else the task or unit this session is working on, or else the folder that `koan where --here` gives. If none fits, warn and stop, as below. Any folder or task in the unit will do, since the script finds the unit.
- **Name:** theirs, or else two to four words you choose for where the work is, such as `login-fix-review`. Letters, digits and hyphens only.

**If no folder or task fits,** because `koan where --here` finds none, or only koan's root, don't look any further, don't write the text, and don't run the script. Don't create a folder, pick one that only loosely fits, or suggest `koan bind`. Reply with just this, with the name filled in, then stop:

> **Nothing was bookmarked: this work has no koan folder.** Don't clear this session yet.
>
> If you don't have a folder for it, create one. One shared folder does for one-offs, under any name, such as:
>
> ```sh
> koan folder create /one-offs --title 'One-offs'
> ```
>
> Then run this, with your folder's path:
>
> ```
> /shingi:bookmark <folder> <name>
> ```

If you're a worker, because this session used /shingi:claim or went on from a bookmark that says so, begin the text with this line, since clearing the session loses that rule:

> This session is a worker on @<id>: keep that task's notes up to date, change nothing else in koan (/shingi:graph and /shingi:bookmark are fine), and never run `koan complete` or `koan unclaim`. When it's done, or you stop early, report it, with any follow-ups, to the coordinator session or the user.

If you're the coordinator, because this session dispatched workers, the user calls it that, or it went on from a bookmark that says so, begin it with this one instead:

> This session is the coordinator for <unit>: its workers report here, and it or the user completes their tasks.

Then write the text, about a page at most, under these headings, leaving out any that would be empty:

- `## Goal`: what the user is after.
- `## Where things stand`: what's done, and what's half done. Say what you haven't verified.
- `## Next step`: the very next thing to do, exact enough to act on.
- `## Decisions`: what was settled and why, what was ruled out, and what the user asked for or corrected along the way. Mark any that aren't in the spec or the task's notes "not in the notes yet", since later phases read those and never bookmarks.
- `## Waiting on`: workers you dispatched that haven't reported back, each by task and job, such as `@42` (`koan-42`); a CI run, someone's review, a question the user hasn't answered.
- `## Where to look`: files with line numbers, koan tasks, branches, PRs, commands that matter.

Point to notes, specs and diffs rather than copying them. Leave out secrets, such as tokens and passwords. The script adds the time, folder, session, directory, branch, commit and number of uncommitted changes.

Run this once, from the directory you're working in:

```sh
"${CLAUDE_PLUGIN_ROOT}/recipes/bookmark/bookmark.sh" <folder or task> <name> <<'END-OF-BOOKMARK'
<the text>
END-OF-BOOKMARK
```

End your reply with the `/shingi:continue …` line it prints, exactly, in a code block of its own, for the user to copy. If it says the session isn't recorded, say so in a few words first. If the output begins with NOT DONE, do what it says instead. Then stop: don't go on with the work.
