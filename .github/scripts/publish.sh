#!/usr/bin/env bash
# publish.sh npm|clawhub — publish the version in package.json, or do nothing
# if that registry already has it, so a failed release can be re-run.
#
# A lookup that fails for any reason other than "not found" is an error.

set -euo pipefail

SLUG="vagrant-skill"

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
name="$(jq -r .name package.json)"
version="$(jq -r .version package.json)"

errors="$(mktemp)"
trap 'rm -f "$errors"' EXIT

lookup_failed() {
    cat "$errors" >&2
    echo "::error::Could not tell whether $1 $version is already published" >&2
    exit 1
}

publish_npm() {
    local found
    if found="$(npm view "${name}@${version}" version 2> "$errors")"; then
        if [[ "$found" == "$version" ]]; then
            echo "npm already has ${name}@${version}, skipping"
            return
        fi
        # Older npm versions report a missing version as empty output.
        [[ -z "$found" ]] || lookup_failed "$name"
    elif ! grep -q 'E404' "$errors"; then
        lookup_failed "$name"
    fi
    npm publish --access public
}

publish_clawhub() {
    local reply stage
    # Logged in first: only the owner can see a version that is not public yet.
    npx --yes clawhub@0.28.0 login --token "$CLAWHUB_TOKEN" --no-browser
    if reply="$(npx --yes clawhub@0.28.0 inspect "$SLUG" --version "$version" --json 2> "$errors")"; then
        if jq -e --arg v "$version" '.version.version == $v' <<< "$reply" > /dev/null; then
            echo "ClawHub already has ${SLUG}@${version}, skipping"
            return
        fi
        stage="$(jq -r --arg v "$version" 'select(.publication.version == $v) | .publication.stage' <<< "$reply")"
        [[ -n "$stage" ]] || lookup_failed "$SLUG"
        echo "::warning::ClawHub already received ${SLUG}@${version} (${stage}), skipping"
        return
    elif ! grep -qE '(Version|Skill) not found' "$errors"; then
        lookup_failed "$SLUG"
    fi
    npx --yes clawhub@0.28.0 publish . --slug "$SLUG" --version "$version"
}

case "${1:-}" in
    npm) publish_npm ;;
    clawhub) publish_clawhub ;;
    *) echo "usage: publish.sh npm|clawhub" >&2; exit 2 ;;
esac
