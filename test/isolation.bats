#!/usr/bin/env bats
# Default VM settings in every Vagrantfile this repo ships.

load support/vagrantfiles

assert_vm_defaults() {
  run evaluate "$1" PROJECT_SRC="$BATS_TEST_TMPDIR"
  [ "$status" -eq 0 ]
  refute_match '^ssh\.forward_agent=true$'
  assert_line "folder /vagrant type= disabled=true"
  # Every folder is either disabled or an rsync copy.
  run grep -v ' type=rsync ' <<< "$(grep ' disabled=false$' <<< "$output")"
  [ -z "$output" ]
}

@test "isolation: root Vagrantfile VM defaults" { assert_vm_defaults root; }
@test "isolation: SKILL.md template VM defaults" { assert_vm_defaults template; }
@test "isolation: nginx-hardened VM defaults" { assert_vm_defaults nginx-hardened; }
@test "isolation: mac-docker-compose VM defaults" { assert_vm_defaults mac-docker-compose; }
@test "isolation: windows-systemd-service VM defaults" { assert_vm_defaults windows-systemd-service; }

@test "isolation: the project is still synced to /project" {
  run evaluate root PROJECT_SRC="$BATS_TEST_TMPDIR"
  assert_line "folder /project type=rsync disabled=false"
  run evaluate template
  assert_line "folder /project type=rsync disabled=false"
}

@test "isolation: VM_FORWARD_AGENT=1 is honoured" {
  for name in root template; do
    run evaluate "$name" VM_FORWARD_AGENT=1
    [ "$status" -eq 0 ]
    assert_line "ssh.forward_agent=true"
  done
}

@test "isolation: other VM_FORWARD_AGENT values keep the default" {
  for name in root template; do
    for value in "" 0 false; do
      run evaluate "$name" VM_FORWARD_AGENT="$value"
      [ "$status" -eq 0 ]
      assert_line "ssh.forward_agent=false"
    done
  done
}
