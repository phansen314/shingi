# shingi

A small repo of **recipes**: scripts, most with a Claude Code skill around them, that compose [koan](https://github.com/phansen314/koan), [sesshin](https://github.com/phansen314/sesshin) and `jq` through their JSON output. It has no binary, no config and no data of its own, and koan and sesshin don't know it exists.

Linux and macOS only.

## The recipes

| Command | What it does | Needs |
|---|---|---|
| [`/shingi:claim <task> [--start]`](recipes/claim/README.md) | Claim a task for this session, and wait. With `--start`, load its notes and start on it. | koan |
| [`/shingi:dispatch <task> [--start] [dir]`](recipes/dispatch/README.md) | Claim a task and start a new session for it, which waits for you or, with `--start`, starts work. The skill asks which if you don't say. | koan, sesshin |
| [`/shingi:worktree <folder> [branch] [dir]`](recipes/worktree/README.md) | Add a git worktree in the repository's `.claude/worktrees`, on a branch named for the folder by default, and bind it to that folder. | koan, git |
| [`/shingi:stale-claims`](recipes/stale-claims/README.md) | List claims whose session is gone, for you to decide on. | koan, sesshin |
| [`/shingi:graph [--hide-complete] [folder or task]`](recipes/graph/README.md) | Draw the task graph of the outermost unit of work above a folder or task, as a `.dot` and `.png` in the unit's `graphs/` material. A session may run it when you ask for a graph. | koan, Graphviz for the PNG |
| [`/shingi:uow <type> <key> [--in <epic>] [title]`](recipes/uow/README.md) | Scaffold a unit of work, marked with its type: an `implementation` (setup, research, spec, implementation, review and cleanup phases, in order), a `research` (scope, investigate, write up), or an `epic` that holds other units. | koan |
| [`/shingi:bookmark [folder or task] [name]`](recipes/bookmark/README.md) | Write down where this session is, in the unit of work's `bookmarks/` material, and get a line to paste after `/clear` to go on from there. A session may run it when you ask for a bookmark. | koan; sesshin if you have it |
| [`/shingi:continue [name, unit or path]`](recipes/continue/README.md) | Go on from a bookmark: load it, by default the one the session you just cleared made or the one waiting here, check whether things have moved, say where they stand, and wait. | koan; sesshin if you have it |
| [`recipes/bookmarks/bookmarks.sh`](recipes/bookmarks/README.md) | List every bookmark as JSON, for other programs. It has no skill. | koan |

Every recipe needs `jq`. koan must be v0.14.0 or later, and sesshin v1.2.0 or later. Each recipe's README says what it reads and writes.

The skills are for you to invoke, so nothing starts work on its own. The exceptions are `/shingi:graph`, which only draws, and `/shingi:bookmark`, which only writes a bookmark, so a session may run them when you ask in words. A worker session has two steps: `/shingi:claim` holds a task and pauses, so you can work on it with that session, and `--start` goes on to start work, claiming first if need be. From a coordinator session, `/shingi:dispatch` opens a worker at either step. A plain `koan claim` reserves a task for later. The scripts run the same way without Claude Code.

koan describes the work, and you manage it from a coordinator session. Sessions using `/shingi:claim`, dispatched or not, are workers: they report when they're done, and the coordinator or you run `koan complete`. Workers mustn't run it, because it breaks Claude's auto mode classifier when the session's working directory is a worktree.

`/shingi:bookmark`, `/shingi:dispatch`, `/shingi:graph`, `/shingi:uow` and `/shingi:worktree` take plain words as well as exact arguments: the session settles the arguments, asks for what's missing, and runs the script once. `/shingi:bookmark` doesn't ask: with no koan folder for the work, it warns that nothing was bookmarked, says how to fix it, and stops. `/shingi:continue` runs its script straight away, and asks you only when it can't tell which bookmark you mean. Each skill pre-approves its own script, but only in the turn it was invoked in. If the session asks you something in text first, the script runs in the next turn and goes through Claude Code's usual permission check: auto mode allows it, and otherwise Claude Code asks.

## Install

Install koan, sesshin and `jq`, each with its own instructions, then the plugin:

```sh
claude plugin marketplace add phansen314/shingi
claude plugin install shingi@shingi
```

Install it for the user rather than a project, so that the sessions `/shingi:dispatch` opens have `/shingi:claim` too.

All your work needs a folder in koan, since that's where [bookmarks](recipes/bookmark/README.md) and notes are kept. For one-offs that don't merit their own, make one shared folder, with any name you like, and name it when you bookmark:

```sh
koan folder create /one-offs --title 'One-offs'
/shingi:bookmark /one-offs zsh-prompt      # in Claude Code
```

There's nothing else to set up. A skill pre-approves its own script, and what the script runs inside isn't checked. What a session does afterwards, such as `koan complete`, goes by the permission rules koan's and sesshin's install scripts set.

## Develop

```sh
tests/run.sh       # needs koan on PATH; each test gets a scratch HOME, so your own tasks are safe
shellcheck -x recipes/lib.sh recipes/*/*.sh tests/run.sh tests/lib.sh tests/stub/sesshin tests/test_*.sh
```

[recipes-spec.md](recipes-spec.md) is the design.

## History

shingi was a Python CLI for units of work: a koan folder for each unit's tasks and a working folder for its notes. koan now has folders with notes and material, and binds worktrees itself, so that job is done, and [`uow`](recipes/uow/README.md) keeps the idea as a typed koan folder. The tool and its specs stay in history at the `v0.4.0` tag, its last release.

If you used it, what it left is yours to keep or remove by hand: its tree under `~/shingi-root`, and `/shingi` in koan. Running `scripts/install.sh --uninstall` from a `v0.4.0` checkout removes its permission rules.
