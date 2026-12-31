# bookmark

Write down where a session is, so that a fresh one can go on from it. Coming back to a session after its prompt cache has expired means paying to read all of it again. A bookmark is about a page.

```sh
/shingi:bookmark                          # the skill, in Claude Code: the session settles the folder and the name
/shingi:bookmark /ABC-123 login-review    # or say them; "bookmark this" works too
recipes/bookmark/bookmark.sh /ABC-123 login-review <where-i-am.md   # the script, with the text on standard input
```

1. **Before you leave,** while the cache is still warm, run `/shingi:bookmark`. The session writes the bookmark from what it already knows, and ends with a line to copy.
2. **When you're back,** run `/clear`, or open a new session in the same directory, and paste the line: [`/shingi:continue <path>`](../continue/README.md). After `/clear`, `/shingi:continue` on its own finds it too. Going back to the old session instead would read all of it again.

The new session checks whether things have moved, says where they stand, and waits for you.

**Where it goes:** `bookmarks/<YYYY-MM-DD-HHMM>-<name>-bookmark.md`, in local time, in the directory of the **nearest** unit of work at or above the folder or task, so all of a unit's phases share one `bookmarks/`. In an epic, that's the unit's folder, not the epic's. Outside any unit, it's the folder itself.

**What's in it:** the script writes the name, time, unit, the folder or task given, working directory, git branch and commit, and how many uncommitted changes there are, if any, the session's sesshin ID and UUID, and what to do on reading it. Without sesshin, or outside a session, it says the session isn't recorded, and writes the rest. The session writes the rest: the goal, where things stand, the next step, decisions, what's being waited on, and where to look. If it's a worker, it says so first, with the rules a worker keeps, and it marks decisions that aren't in the spec or the task's notes yet.

**Needs:** koan v0.14.0 or later, and `jq`. `git` for the branch, commit and uncommitted changes, if the directory is in a repository. sesshin v1.2.0 or later to record the session.

**Reads:** the folder or task, and each folder's `extra.shingi.uow`, and this session's record in sesshin. **Writes:** the one file, which koan keeps as the folder's material. Nothing in koan's database. Nothing removes old bookmarks: delete them as you like.

**Refuses**, with a first line beginning `NOT DONE:` and exit 0, when the name holds anything but letters, digits and hyphens, the text is empty or blank, koan can't show the folder or task, it's koan's root or a task in it, the file already exists, or it can't be written. Nothing is written then. Bad usage exits 2.
