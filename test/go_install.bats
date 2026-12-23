#!/usr/bin/env bats
# GO_VERSION reaches the provisioner, and install_go never leaves the VM
# without a working Go or with an unverified one.

load support/vagrantfiles

SETUP="$BATS_TEST_DIRNAME/../scripts/setup.sh"

setup() {
  ROOT="$BATS_TEST_TMPDIR/root"
  STUBS="$BATS_TEST_TMPDIR/bin"
  CALLS="$BATS_TEST_TMPDIR/calls"
  mkdir -p "$ROOT/usr/local/go/bin" "$ROOT/etc/profile.d" "$STUBS"
  : > "$CALLS"
  fake_go 1.0.0 > "$ROOT/usr/local/go/bin/go"
  chmod +x "$ROOT/usr/local/go/bin/go"

  # The VM has sha256sum; older macOS hosts running this test only have shasum.
  if ! command -v sha256sum > /dev/null; then
    printf '#!/bin/sh\nexec shasum -a 256 "$@"\n' > "$STUBS/sha256sum"
    chmod +x "$STUBS/sha256sum"
  fi

  # What the stub "tarball" contains, and the checksum list that matches it.
  export CALLS TARBALL_BODY="tarball" CURL_FAIL=""
  local sum
  sum="$(printf '%s' "$TARBALL_BODY" | PATH="$STUBS:$PATH" sha256sum | cut -d' ' -f1)"
  export CHECKSUMS="[{\"version\":\"go9.9.9\",\"files\":[{\"filename\":\"go9.9.9.linux-amd64.tar.gz\",\"sha256\":\"$sum\"}]}]"

  cat > "$STUBS/curl" <<'STUB'
#!/usr/bin/env bash
echo "curl $*" >> "$CALLS"
out=""
while [ $# -gt 0 ]; do
  if [ "$1" = -o ]; then out="$2"; shift; fi
  shift
done
if [ -n "$out" ]; then
  [ "$CURL_FAIL" = tarball ] && exit 22
  printf '%s' "$TARBALL_BODY" > "$out"
else
  [ "$CURL_FAIL" = checksums ] && exit 22
  printf '%s' "$CHECKSUMS"
fi
STUB
  cat > "$STUBS/tar" <<'STUB'
#!/usr/bin/env bash
echo "tar $*" >> "$CALLS"
while [ $# -gt 0 ]; do
  if [ "$1" = -C ]; then dest="$2"; shift; fi
  shift
done
[ -n "${TAR_FAIL:-}" ] && exit 2
mkdir -p "$dest/go/bin"
printf '#!/bin/sh\necho "go version go9.9.9 linux/amd64"\n' > "$dest/go/bin/go"
chmod +x "$dest/go/bin/go"
STUB
  chmod +x "$STUBS/curl" "$STUBS/tar"
}

fake_go() {
  printf '#!/bin/sh\necho "go version go%s linux/amd64"\n' "$1"
}

# Runs install_go from setup.sh for GO_VERSION=9.9.9 on amd64 inside $ROOT.
install_go() {
  run env PATH="$STUBS:$PATH" GO_VERSION="${1:-9.9.9}" bash -c \
    'source "$1" && ROOT="$2" ARCH=x86_64 && install_go' _ "$SETUP" "$ROOT"
}

installed_version() {
  "$ROOT/usr/local/go/bin/go" version | awk '{print $3}'
}

# assert_old_go_kept <error message>
assert_old_go_kept() {
  [ "$status" -ne 0 ]
  [[ "$output" == *"$1"* ]]
  [ "$(installed_version)" = go1.0.0 ]
  # Nothing half-installed is left next to it.
  [ "$(ls -A "$ROOT/usr/local")" = go ]
}

@test "go_install: GO_VERSION reaches the setup provisioner" {
  run evaluate root GO_VERSION=9.9.9
  [ "$status" -eq 0 ]
  assert_line "provision setup env.GO_VERSION=9.9.9"
}

@test "go_install: unset or empty GO_VERSION leaves the default to setup.sh" {
  run evaluate root
  refute_match 'env\.GO_VERSION'
  run evaluate root GO_VERSION=
  refute_match 'env\.GO_VERSION'
}

@test "go_install: a verified download replaces the old Go" {
  install_go
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(installed_version)" = go9.9.9 ]
  [ "$(ls -A "$ROOT/usr/local")" = go ]
  [ -f "$ROOT/etc/profile.d/go.sh" ]
}

@test "go_install: the requested version already present downloads nothing" {
  install_go 1.0.0
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "go_install: empty checksum response fails and keeps the old Go" {
  CHECKSUMS=""
  install_go
  assert_old_go_kept "No published checksum"
  ! grep -q '^tar ' "$CALLS"
}

@test "go_install: version missing from the checksum list fails and keeps the old Go" {
  CHECKSUMS="[]"
  install_go
  assert_old_go_kept "No published checksum"
  ! grep -q '^tar ' "$CALLS"
}

@test "go_install: wrong checksum fails and keeps the old Go" {
  TARBALL_BODY="tampered"
  install_go
  assert_old_go_kept "Checksum mismatch"
  ! grep -q '^tar ' "$CALLS"
}

@test "go_install: failed downloads keep the old Go" {
  for CURL_FAIL in tarball checksums; do
    install_go
    assert_old_go_kept "Could not"
  done
  ! grep -q '^tar ' "$CALLS"
}

@test "go_install: failed extraction keeps the old Go" {
  export TAR_FAIL=1
  install_go
  assert_old_go_kept "Could not extract"
}
