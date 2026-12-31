# continue

Go on from a bookmark that [`bookmark`](../bookmark/README.md) wrote, usually right after `/clear`. The session reads the bookmark, checks whether things have moved, says where they stand, and waits for you.

```sh
/shingi:continue                    # after /clear: the bookmark this session's predecessor made
/shingi:continue ~/koan-root/tree/…/2026-12-30-1615-login-review-bookmark.md   # the line /shingi:bookmark ended with
recipes/continue/continue.sh <path>                                            # the script, which prints the bookmark
```

**Which bookmark:**

1. **A path:** that file, which must be a bookmark in koan's tree.
2. **Nothing, after `/clear`:** the bookmark made by the session you cleared. `/clear` starts a new session in the same Claude Code process, so the script goes back through the earlier sessions in this process, latest first, to one whose newest bookmark hasn't been continued. Other sessions' bookmarks don't get in the way, however new.

**Prints** a first line beginning `BOOKMARK:`, with its name, its age and why it was chosen, then a warning if it was made in another directory, then the bookmark. The script prints the file, so Claude Code needs no `Read` permission for `~/koan-root`. A bookmark over 25,000 characters is replaced by its path, since Claude Code collapses longer output to a preview.

**Needs:** koan v0.14.0 or later, and `jq`. With sesshin v1.2.0 or later, it can also find the bookmark of the session you cleared, and say which session continued a bookmark.

**Reads:** each folder's `bookmarks/` material, and sesshin's sessions: their process, liveness and when they ended. **Writes:** one line at the end of the bookmark it loads, `Continued by #<sesshin ID> (<UUID>) at <time>`, or `Continued at <time>` when the session isn't known. That line is what makes a bookmark count as already continued. Nothing in koan's database, and nothing in sesshin.

**Refuses**, with a first line beginning `NOT DONE:` and exit 0, when the path doesn't exist or isn't a bookmark in koan's tree, there are no bookmarks, or koan is missing or fails.
