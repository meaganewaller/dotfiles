#!/usr/bin/env bats

load test_helper

# One tool, one entry in the global mise [tools] table.
#
# mise installs every entry, but a shim can only run one of them. A bare
# registry name and a backend-qualified key for the same tool install side by
# side, and the shim runs the bare one. So when Renovate bumps the pinned
# "aqua:pnpm/pnpm", the pnpm that actually runs stays wherever `pnpm = "latest"`
# resolved on first install: 11.12.0 while 12.19.0 sat unused (dotfiles-d6b).

# Prints the [tools] keys of the rendered global config, one per line, unquoted.
global_tool_keys() {
	local REPO_ROOT
	REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
	chezmoi execute-template --file "$REPO_ROOT/home/dot_config/mise/config.toml.tmpl" |
		awk '/^\[tools\]/ { t = 1; next } /^\[/ { t = 0 } t && /^[^#[:space:]]/' |
		sed -E 's/[[:space:]]*=.*//; s/"//g'
}

@test "no bare tool name shadows a backend-qualified entry for the same tool" {
	local keys bare hits=""
	keys="$(global_tool_keys)"
	[ -n "$keys" ] || fail "rendered no [tools] keys"

	# A bare name collides with any qualified key whose last path segment it is:
	# pnpm with aqua:pnpm/pnpm, fnox with github:jdx/fnox.
	for bare in $(grep -v ':' <<<"$keys"); do
		hits="$hits$(grep ':' <<<"$keys" | grep -E "[:/]${bare}\$" | sed "s|^| $bare shadows |")"
	done
	[ -z "$hits" ] || fail "$hits"
}

@test "no tool is pinned under two backends" {
	local dups
	# aqua:owner/repo and github:owner/repo are the same tool. Different owners
	# sharing a repo name (aqua:cli/cli, aqua:docker/cli) are not.
	dups="$(global_tool_keys | grep ':' | sed -E 's/^[^:]+://' | sort | uniq -d)"
	[ -z "$dups" ] || fail "pinned under more than one backend: $dups"
}

@test "corepack does not shadow the pinned pnpm" {
	local REPO_ROOT hits
	REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"

	# Corepack links pnpm into every node install's bin, ahead of the aqua pin,
	# and runs its own default (11.0.9) instead. Nothing here needs it: pnpm
	# itself switches to a project's packageManager version.
	hits="$(grep -rn "MISE_NODE_COREPACK" "$REPO_ROOT/home" 2>/dev/null |
		grep -vE ":[[:space:]]*#" || true)"
	[ -z "$hits" ] || fail "corepack is enabled for mise's node installs: $hits"
}
