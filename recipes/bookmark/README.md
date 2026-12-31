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

**The work needs a koan folder.** If you name none, the session isn't clearly working on one, and the directory isn't bound to one, the session warns that nothing was bookmarked, says how to fix it, and stops. It never creates a folder or guesses at one. For one-offs, make one shared folder, with any name, and name it each time, from any directory:

```sh
koan folder create /one-offs --title 'One-offs'
/shingi:bookmark /one-offs zsh-prompt
```

**A dispatched worker** should go on with `/clear`, in the same window, which keeps its sesshin job, `koan-<id>`. An ordinary new window has no job, so [`stale-claims`](../stale-claims/README.md) would list the task as abandoned, and `sesshin focus koan-42` wouldn't find the session. If its window is closed, open one with the job:

```sh
sesshin spawn --job koan-42 --cwd <its directory> --prompt '/shingi:continue <path>'
```

**Where it goes:** a directory of its own, `bookmarks/<YYYY-MM-DD-HHMM>-<name>/`, in local time, in the directory of the **nearest** unit of work at or above the folder or task, so all of a unit's phases share one `bookmarks/`. In an epic, that's the unit's folder, not the epic's. Outside any unit, it's the folder itself.

**`bookmark.md`** is what the next session reads, and you can too. The script writes a heading: the name, time, unit, the folder or task given, working directory, git branch and commit, how many uncommitted changes there are, if any, and what to do on reading it. The session writes the text: the goal, where things stand, the next step, decisions, what's being waited on, and where to look. If it's a worker, it says so first, with the rules a worker keeps. If it's the coordinator, it says that, and lists the workers it's waiting on. It marks decisions that aren't in the spec or the task's notes yet.

**`metadata.json`** is what the scripts read. `made` is written here, and [`continue`](../continue/README.md) adds to `continued` each time it loads the bookmark. [`bookmarks`](../bookmarks/README.md) lists them all, for other programs:

```json
{
  "v": 1,
  "made": {
    "at": "2026-12-30T16:15:42Z",
    "session": 12,
    "uuid": "0b6c5a3e-…",
    "pid": 4945,
    "pid_started_at": "linux:…",
    "checkout": "/home/me/api",
    "about": "task @7 (/ABC-123/review)"
  },
  "continued": []
}
```

`session` and `uuid` are the session's sesshin ID and its UUID. `pid` and `pid_started_at` are its Claude Code process, which `/clear` keeps, so they link one session to the next. `checkout` is the git checkout, or else the directory. `about` is the folder or task given, when it isn't the unit itself. Without sesshin, or outside a session, the session and process are left out, and the output says so.

**Needs:** koan v0.14.0 or later, and `jq`. `git` for the branch, commit and uncommitted changes, if the directory is in a repository. sesshin v1.2.0 or later to record the session.

**Reads:** the folder or task, each folder's `extra.shingi.uow`, and this session's record in sesshin. **Writes:** the one directory, which koan keeps as the folder's material. Nothing in koan's database. Nothing removes old bookmarks: delete their directories as you like.

**Refuses**, with a first line beginning `NOT DONE:` and exit 0, when the name holds anything but letters, digits and hyphens, the text is empty or blank, koan can't show the folder or task, it's koan's root or a task in it, the bookmark already exists, or it can't be written. Nothing is written then. For koan's root, or a folder that doesn't exist, it also prints the commands that create one and bookmark in it. Bad usage exits 2.
