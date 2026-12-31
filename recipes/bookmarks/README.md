# bookmarks

List every bookmark that [`bookmark`](../bookmark/README.md) wrote, as JSON, for other programs. It changes nothing. It has no skill: to pick one yourself, use [`/shingi:continue`](../continue/README.md).

```sh
recipes/bookmarks/bookmarks.sh
recipes/bookmarks/bookmarks.sh | jq -r '.result.bookmarks[] | select(.waiting) | .path'
```

**Which path to call:** the one in a clone of this repository, or `~/.claude/plugins/marketplaces/shingi/recipes/bookmarks/bookmarks.sh`, where Claude Code keeps the marketplace it installed the plugin from. Not the one under `~/.claude/plugins/cache`, whose path changes with each version.

**Prints** an envelope, with `.result.bookmarks`, newest first, or empty when there are none:

```json
{
  "ok": true,
  "result": {
    "bookmarks": [
      {
        "path": "/home/me/koan-root/tree/…/bookmarks/2026-12-30-1615-login-review",
        "name": "login-review",
        "unit": "/ABC-123",
        "about": "task @7 (/ABC-123/review)",
        "waiting": true,
        "made": {"at": "2026-12-30T16:15:42Z", "session": 12, "…": "…"},
        "continued": []
      }
    ]
  },
  "warnings": []
}
```

- `path` is the bookmark's directory, which `/shingi:continue <path>` takes.
- `unit` is the koan path of the folder that holds it: the nearest unit of work, or, outside any unit, the folder itself.
- `about` is the folder or task it was made for, or null when that's the unit itself.
- `waiting` means what it does in [`continue`](../continue/README.md): it hasn't been continued, and its session hasn't made a newer one in the same unit. Its session may still be running, so it doesn't always need picking up. With sesshin, match `made.uuid` to a live session's `session_id` to tell.
- `made` and `continued` are as in [`metadata.json`](../bookmark/README.md). `continued` has an entry for each time it was loaded, oldest first.

A bookmark whose `metadata.json` can't be read, or isn't as `bookmark` wrote it, is left out.

**Needs:** koan v0.14.0 or later, and `jq`. Not sesshin.

**Reads:** koan's folders, and each bookmark's `metadata.json`. **Writes:** nothing.

**When it fails,** because a tool is missing or koan refuses, it prints `{"ok":false,"error":{"message":"…"}}` and exits 1, unlike the recipes that skills run. Bad usage prints to standard error and exits 2.
