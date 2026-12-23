#!/usr/bin/env bats
# The base box can be redirected with VM_BOX, VM_BOX_URL and VM_BOX_VERSION in
# every Vagrantfile this repo ships, including the template in SKILL.md.

load support/vagrantfiles

assert_override() {
  run evaluate "$1" VM_BOX=x/y VM_BOX_URL=file:///b.json VM_BOX_VERSION=1.2.3
  [ "$status" -eq 0 ]
  assert_line "vm.box=x/y"
  assert_line "vm.box_url=file:///b.json"
  assert_line "vm.box_version=1.2.3"
}

assert_default() {
  run evaluate "$@"
  [ "$status" -eq 0 ]
  assert_line "vm.box=bento/ubuntu-24.04"
  refute_match '^vm\.box_(url|version)='
}

@test "box_source: root Vagrantfile honours the overrides" { assert_override root; }
@test "box_source: SKILL.md template honours the overrides" { assert_override template; }
@test "box_source: nginx-hardened honours the overrides" { assert_override nginx-hardened; }
@test "box_source: mac-docker-compose honours the overrides" { assert_override mac-docker-compose; }
@test "box_source: windows-systemd-service honours the overrides" { assert_override windows-systemd-service; }

@test "box_source: every Vagrantfile defaults to bento/ubuntu-24.04 with no URL or version" {
  for name in root template $EXAMPLES; do
    assert_default "$name"
  done
}

@test "box_source: empty variables count as unset" {
  for name in root template $EXAMPLES; do
    assert_default "$name" VM_BOX= VM_BOX_URL= VM_BOX_VERSION=
  done
}
