# continue

Go on from a bookmark that [`bookmark`](../bookmark/README.md) wrote, usually right after `/clear`. The session reads the bookmark, checks whether things have moved in the directory it was made in, says where they stand, and waits for you.

```sh
/shingi:continue                    # after /clear: the bookmark this session's predecessor made
/shingi:continue login-review       # by name, or part of one
/shingi:continue /ABC-123           # from that unit
/shingi:continue ~/koan-root/tree/…/2026-12-30-1615-login-review   # the line /shingi:bookmark ended with
recipes/continue/continue.sh [name, unit or path]                  # the script, which prints the bookmark, or a list
```

For every bookmark as JSON, for a program to read, use [`bookmarks`](../bookmarks/README.md).

**Which bookmark:** the first of these that applies. It always says which one it loaded, how old it is and why.

1. **A path:** that bookmark's directory, which must be in koan's tree.
2. **A unit,** as its koan path, or any folder in it: steps 4 to 6, with only that unit's bookmarks, and "here" meaning that unit. A unit inside an epic keeps its own, so naming the epic finds only the epic's.
3. **A name,** or part of one, ignoring case; spaces count as hyphens. An exact name beats a partial one, and a bookmark from here comes before the others. If one matches, it's loaded, even if it was already continued. If several do, you choose. When one session used a name more than once in a unit, only its newest counts.
4. **Nothing, after `/clear`:** the last bookmark that the earlier sessions in this window made or continued. `/clear` keeps the Claude Code process, and each bookmark records the process that made it and any that continued it, so other sessions' bookmarks don't get in the way, however new. If that bookmark isn't waiting any more, you choose, with it first; older ones are never loaded in its place.
5. **Nothing, otherwise:** the one waiting here. If there are several, or its session is still live, you choose.
6. **Nothing waiting here:** you choose from those waiting elsewhere, or, if none are, from the latest of all.

**Waiting** means it hasn't been continued, and its session hasn't made a newer one in the same unit. A bookmark belongs to its session, not its name, so two sessions that chose the same name have one each. **Here** is this git checkout, or this directory's unit.

If you make a bookmark, then finish the work in the same session after all, it stays waiting until you continue or delete it.

**When you choose,** the script prints a first line beginning `CHOOSE:`, then at most 10 bookmarks, newest first (after the last one used, in step 4), each with a label, a description and a path, and marks none of them. The skill shows the first four as a menu, names the others, and takes a name typed under "Other". Your pick is then loaded by its path.

**Prints** a first line beginning `BOOKMARK:`, with its name, its age and why it was chosen, then a warning if it was made in another checkout, and when it was last continued, if it was, then its `bookmark.md`. The script prints the file, so Claude Code needs no `Read` permission for `~/koan-root`. A bookmark over 25,000 characters is replaced by its path, since Claude Code collapses longer output to a preview.

**Needs:** koan v0.14.0 or later, and `jq`. With sesshin v1.2.0 or later, it also knows which process this session is in, to find the bookmark from before `/clear`, and tells when a bookmark's session is still live. Without it, those are skipped, and the output says so where it matters.

**Reads:** each folder's `extra.shingi.uow` and `bookmarks/` material, each one's `metadata.json`, the working directory's folder and git checkout, and, from sesshin, this session and which sessions are live. **Writes:** the `metadata.json` of the bookmark it loads, adding an entry to `continued`, with the same fields as the `made` that [`bookmark`](../bookmark/README.md) wrote. That entry is what makes a bookmark count as already continued. Nothing in koan's database, and nothing in sesshin.

**Refuses**, with a first line beginning `NOT DONE:` and exit 0, when the path is neither a bookmark nor a folder in koan's tree, the unit has no bookmarks, no name matches, there are no bookmarks, or koan is missing or fails.
