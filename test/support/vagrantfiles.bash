# Shared helpers for tests that evaluate Vagrantfiles through vagrant_stub.rb.

REPO_ROOT="$BATS_TEST_DIRNAME/.."
EXAMPLES="nginx-hardened mac-docker-compose windows-systemd-service"

# Path of the Vagrantfile named by $1: root, template (the block in SKILL.md
# that agents copy into user projects) or an example directory.
vagrantfile_path() {
  case "$1" in
    root) echo "$REPO_ROOT/Vagrantfile" ;;
    template)
      awk '/^```ruby$/ {on=1; next} /^```$/ && on {exit} on' \
        "$REPO_ROOT/SKILL.md" > "$BATS_TEST_TMPDIR/Vagrantfile"
      grep -q 'Vagrant.configure' "$BATS_TEST_TMPDIR/Vagrantfile" || return 1
      echo "$BATS_TEST_TMPDIR/Vagrantfile"
      ;;
    *) echo "$REPO_ROOT/examples/$1/Vagrantfile" ;;
  esac
}

# evaluate <name> [VAR=value ...] prints the settings of that Vagrantfile,
# ignoring any VM_* or GO_VERSION set in the caller's environment.
evaluate() {
  local file
  file="$(vagrantfile_path "$1")" || return 1
  shift
  env -u VM_BOX -u VM_BOX_URL -u VM_BOX_VERSION -u VM_FORWARD_AGENT \
    -u VM_CPUS -u VM_MEMORY -u VM_NAME -u GO_VERSION -u PROJECT_SRC "$@" \
    ruby "$REPO_ROOT/test/support/vagrant_stub.rb" "$file" 2>/dev/null
}

# assert_line <line> / refute_match <regex> check bats' $output.
assert_line() {
  grep -qxF -- "$1" <<< "$output" || { echo "missing: $1"; echo "$output"; return 1; }
}

refute_match() {
  if grep -E -- "$1" <<< "$output"; then
    echo "unexpected match for: $1"
    return 1
  fi
}
