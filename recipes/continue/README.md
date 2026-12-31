# continue

Go on from a bookmark that [`bookmark`](../bookmark/README.md) wrote, usually right after `/clear`. The session reads the bookmark, checks whether things have moved, says where they stand, and waits for you.

```sh
/shingi:continue                    # after /clear: the bookmark this session's predecessor made
/shingi:continue login-review       # by name, or part of one
/shingi:continue ~/koan-root/tree/…/2026-12-30-1615-login-review-bookmark.md   # the line /shingi:bookmark ended with
recipes/continue/continue.sh [name or path]                                    # the script, which prints the bookmark, or a list
```

**Which bookmark:** the first of these that applies. It always says which one it loaded, how old it is and why.

1. **A path:** that file, which must be a bookmark in koan's tree.
2. **A name,** or part of one, ignoring case; spaces count as hyphens. An exact name beats a partial one, and this directory's unit comes before the others. If one name matches, its newest bookmark is loaded, even one already continued. If several do, you choose. The same name in two units is two names.
3. **Nothing, after `/clear`:** the bookmark made by the session you cleared. `/clear` starts a new session in the same Claude Code process, so the script goes back through the earlier sessions in this process, latest first, to one whose newest bookmark hasn't been continued. Other sessions' bookmarks don't get in the way, however new.
4. **Nothing, otherwise:** the newest bookmark of each name in this directory's unit, less those already continued. If that's one, and its session isn't still live, it's loaded. Otherwise you choose.
5. **No unit here, or nothing waiting in it:** you choose from the latest in every unit.

**When you choose,** the script prints a first line beginning `CHOOSE:`, then at most 10 bookmarks, newest first, each with a label, a description and a path, and marks none of them. The skill shows the newest four as a menu, and takes a name typed under "Other". Your pick is then loaded by its path.

**Prints** a first line beginning `BOOKMARK:`, with its name, its age and why it was chosen, then a warning if it was made in another directory, then the bookmark. The script prints the file, so Claude Code needs no `Read` permission for `~/koan-root`. A bookmark over 25,000 characters is replaced by its path, since Claude Code collapses longer output to a preview.

**Needs:** koan v0.14.0 or later, and `jq`. With sesshin v1.2.0 or later, it can also find the bookmark of the session you cleared, tell when a bookmark's session is still live, and say which session continued a bookmark. Without it, those are skipped, and the output says so where it matters.

**Reads:** each folder's `extra.shingi.uow` and `bookmarks/` material, the working directory's folder, and sesshin's sessions: their process, liveness and when they ended. **Writes:** one line at the end of the bookmark it loads, `Continued by #<sesshin ID> (<UUID>) at <time>`, or `Continued at <time>` when the session isn't known. That line is what makes a bookmark count as already continued. Nothing in koan's database, and nothing in sesshin.

**Refuses**, with a first line beginning `NOT DONE:` and exit 0, when the path doesn't exist or isn't a bookmark in koan's tree, no name matches, there are no bookmarks, or koan is missing or fails.
