#!/usr/bin/env bash
# Install the pinned language servers and tools from lua/config/tools.lua via mason.
# Ensures mason's own prerequisites first (unzip, curl, tar, gzip, git, python3-venv, node/npm),
# because mason fails package by package without them (clangd needs unzip, clang-format needs venv).
# Usage: install-tools.sh [--check]   (--check: report only, install nothing)
set -euo pipefail

check_only=0
[[ ${1:-} == --check ]] && check_only=1

missing_apt=()
need() { command -v "$1" >/dev/null 2>&1 || missing_apt+=("$2"); }
need unzip unzip
need curl curl
need tar tar
need gzip gzip
need git git
need python3 python3
python3 -m venv --help >/dev/null 2>&1 || missing_apt+=(python3-venv)

if ((${#missing_apt[@]})); then
	echo "missing prerequisites: ${missing_apt[*]}"
	((check_only)) && exit 1
	if command -v apt-get >/dev/null; then
		sudo apt-get update -qq
		sudo apt-get install -y "${missing_apt[@]}"
	elif command -v brew >/dev/null; then
		brew install "${missing_apt[@]/python3-venv/}"
	else
		echo "install ${missing_apt[*]} with your package manager, then rerun" >&2
		exit 1
	fi
fi

# npm packages (pyright, bash-language-server, markdownlint) need node; not installed here
if ! command -v npm >/dev/null; then
	echo "npm not found: pyright, bash-language-server and markdownlint will fail (install node, e.g. via nvm)" >&2
	((check_only)) && exit 1
fi
# behind a TLS-inspecting proxy npm only trusts the system bundle if told to (the live zshrc sets this)
if [[ -z ${NODE_EXTRA_CA_CERTS:-} && -r /etc/ssl/certs/ca-certificates.crt ]]; then
	export NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt
fi

specs=$(nvim --headless -l /dev/stdin <<'EOF'
vim.opt.rtp:prepend(vim.fn.stdpath("config"))
io.stdout:write(table.concat(require("config.tools").specifiers(), " "))
EOF
)
echo "pinned: $specs"
((check_only)) && exit 0

# headless :MasonInstall blocks until done and exits non-zero if any package fails
# shellcheck disable=SC2086
nvim --headless -c "lua require('lazy').load({ plugins = { 'mason.nvim' } })" -c "MasonInstall $specs" -c "qall"
echo "done"
