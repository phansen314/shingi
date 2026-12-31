#!/usr/bin/env bash
# Lists every bookmark that bookmark.sh wrote, as JSON, for other programs. Changes nothing.
# See README.md beside this file. No skill runs this, so failures are JSON too, and exit 1.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=recipes/lib.sh
. "$here/../lib.sh"

[ $# -eq 0 ] || usage "bookmarks.sh"

# fail_json MESSAGE: the failure as an envelope. Made without jq, which may be what's missing.
fail_json() {
	local message=${1//\\/\\\\}
	message=${message//\"/\\\"}
	printf '{"ok":false,"error":{"message":"%s"}}\n' "${message//[[:cntrl:]]/ }"
}

# shellcheck disable=SC2034 # require_koan reads it
say=fail_json
require_koan || exit 1

if ! folders=$(koan folder list --limit null --fields path,ref,dir 2>/dev/null); then
	reason=$(jq -r '.error.message // empty' 2>/dev/null <<<"$folders")
	fail_json "koan couldn't list the folders${reason:+: $reason}"
	exit 1
fi

if ! bookmarks=$(list_bookmarks "$folders" 2>/dev/null) || [ -z "$bookmarks" ]; then
	fail_json "the bookmarks couldn't be read"
	exit 1
fi

jq -c '{
	ok: true,
	result: {bookmarks: map({path, name, unit, about, waiting, made, continued})},
	warnings: []
}' <<<"$bookmarks"
