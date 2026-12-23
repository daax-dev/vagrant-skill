#!/usr/bin/env bats
# Release order, pinned dependencies, and publish steps that can be re-run.

REPO_ROOT="$BATS_TEST_DIRNAME/.."
WORKFLOWS="$REPO_ROOT/.github/workflows"
PUBLISH="$REPO_ROOT/.github/scripts/publish.sh"

check() {
  ruby "$BATS_TEST_DIRNAME/support/workflow_check.rb" "$@"
}

# Stub npm and npx (which runs clawhub). Each prints the canned lookup reply
# and records every call.
setup() {
  export CALLS="$BATS_TEST_TMPDIR/calls" LOOKUP_OUT="" LOOKUP_ERR="" LOOKUP_STATUS=0
  export PUBLISH_STATUS=0 CLAWHUB_TOKEN=stub-token
  VERSION="$(jq -r .version "$REPO_ROOT/package.json")"
  : > "$CALLS"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/npm" <<'STUB'
#!/usr/bin/env bash
echo "$(basename "$0") $*" >> "$CALLS"
case " $* " in
  *" view "* | *" inspect "*)
    [ -z "$LOOKUP_OUT" ] || printf '%s\n' "$LOOKUP_OUT"
    [ -z "$LOOKUP_ERR" ] || printf '%s\n' "$LOOKUP_ERR" >&2
    exit "$LOOKUP_STATUS" ;;
  *" publish "*) exit "$PUBLISH_STATUS" ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/npm"
  cp "$BATS_TEST_TMPDIR/bin/npm" "$BATS_TEST_TMPDIR/bin/npx"
}

publish() {
  run env PATH="$BATS_TEST_TMPDIR/bin:$PATH" bash "$PUBLISH" "$1"
  echo "$output"
}

# assert_published <times>
assert_published() {
  [ "$(grep -cE ' publish( |$)' "$CALLS")" -eq "$1" ]
}

# ─── Workflow files ──────────────────────────────────────────────────────────

@test "workflows: npm publishes before ClawHub, and the tag comes last" {
  check order "$WORKFLOWS/publish.yml"
}

@test "workflows: every action is pinned to a commit SHA" {
  check actions "$WORKFLOWS"/*.yml
}

@test "workflows: every npx package has an exact version" {
  check packages "$WORKFLOWS"/*.yml "$REPO_ROOT"/.github/scripts/*.sh
}

# ─── npm ─────────────────────────────────────────────────────────────────────

@test "publish npm: version present is skipped" {
  LOOKUP_OUT="$VERSION"
  publish npm
  [ "$status" -eq 0 ]
  assert_published 0
}

@test "publish npm: version absent is published once" {
  LOOKUP_ERR="npm error code E404" LOOKUP_STATUS=1
  publish npm
  [ "$status" -eq 0 ]
  assert_published 1
}

@test "publish npm: an empty reply also means absent" {
  publish npm
  [ "$status" -eq 0 ]
  assert_published 1
}

@test "publish npm: a failed lookup stops the release" {
  LOOKUP_ERR="npm error code ECONNREFUSED" LOOKUP_STATUS=1
  publish npm
  [ "$status" -ne 0 ]
  assert_published 0
}

@test "publish npm: a failed publish fails the step" {
  PUBLISH_STATUS=1
  publish npm
  [ "$status" -ne 0 ]
  assert_published 1
}

# ─── ClawHub ─────────────────────────────────────────────────────────────────

@test "publish clawhub: version present is skipped" {
  LOOKUP_OUT="{\"version\":{\"version\":\"$VERSION\"}}"
  publish clawhub
  [ "$status" -eq 0 ]
  assert_published 0
}

@test "publish clawhub: version submitted but not public yet is skipped with a warning" {
  LOOKUP_OUT="{\"version\":null,\"publication\":{\"version\":\"$VERSION\",\"stage\":\"pending_checks\"}}"
  publish clawhub
  [ "$status" -eq 0 ]
  [[ "$output" == *"::warning::"*"pending_checks"* ]]
  assert_published 0
}

@test "publish clawhub: version absent is published once" {
  LOOKUP_ERR="Error: Version not found" LOOKUP_STATUS=1
  publish clawhub
  [ "$status" -eq 0 ]
  assert_published 1
}

@test "publish clawhub: a failed lookup stops the release" {
  LOOKUP_ERR="Network request failed." LOOKUP_STATUS=1
  publish clawhub
  [ "$status" -ne 0 ]
  assert_published 0
}

@test "publish clawhub: an unexpected reply stops the release" {
  LOOKUP_OUT='{"version":null}'
  publish clawhub
  [ "$status" -ne 0 ]
  assert_published 0
}

@test "publish clawhub: a failed publish fails the step" {
  LOOKUP_ERR="Error: Version not found" LOOKUP_STATUS=1 PUBLISH_STATUS=1
  publish clawhub
  [ "$status" -ne 0 ]
  assert_published 1
}
