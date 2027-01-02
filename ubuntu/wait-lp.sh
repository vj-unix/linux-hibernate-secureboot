#!/usr/bin/env bash
# Wait for Launchpad to build the kernel; fail if the build fails.
# Usage: PPA=owner/name ubuntu/wait-lp.sh VERSION
set -euo pipefail

version=${1:?usage: wait-lp.sh VERSION}
api=https://api.launchpad.net/1.0/~${PPA%/*}/+archive/ubuntu/${PPA#*/}
deadline=$((SECONDS + ${WAIT_SECONDS:-18000}))

get() { curl -fsS --retry 5 --retry-all-errors -G "$@"; }

while [ "$SECONDS" -lt "$deadline" ]; do
    source=$(get "$api" --data-urlencode ws.op=getPublishedSources \
        --data-urlencode source_name=linux --data-urlencode exact_match=true \
        --data-urlencode "version=$version" | jq -r '.entries[0].self_link // empty') || source=
    if [ -n "$source" ]; then
        builds=$(get "$source" --data-urlencode ws.op=getBuilds |
            jq -r '.entries[] | "\(.buildstate)|\(.web_link)"') || builds=
        echo "$(date -u +%T) ${builds:-no builds yet}"
        if grep -qE '^(Failed|Dependency wait|Chroot problem|Cancel|Build for superseded)' <<< "$builds"; then
            exit 1
        fi
        if [ -n "$builds" ] && ! grep -qv '^Successfully built|' <<< "$builds"; then
            exit 0
        fi
    else
        echo "$(date -u +%T) waiting for Launchpad to accept $version"
    fi
    sleep 300
done
echo "Timed out. Check Launchpad: the upload may be rejected, queued or still building." >&2
exit 1
