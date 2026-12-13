#!/usr/bin/env bash
# install.sh: link these dotfiles into $HOME and fetch what they rely on.
#
#   git clone <this repo> ~/dotfiles && ~/dotfiles/install.sh
#
# Safe to re-run: links that are already right are left alone, clones that
# exist are not touched, and plugin installs only fill in what is missing.
# A live file that has drifted from the repo is backed up, and its extra
# lines move to the untracked local file (~/.zshrc.local, tmux.local.conf).
#
# Works on Linux, WSL2 and macOS. Written for bash 3.2 (macOS /bin/bash) and
# BSD userland: no readlink -f, no sed -i, no GNU-only flags.
#
# Options:
#   --no-plugins   only link; skip oh-my-zsh, TPM and nvim plugin downloads
#   -h, --help     show this help
set -eu

DOTFILES=$(cd "$(dirname "$0")" && pwd -P)
CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}
ZDOT=${ZDOTDIR:-$HOME}
STAMP=$(date +%Y%m%d-%H%M%S)
WITH_PLUGINS=1

for arg in "$@"; do
    case $arg in
        --no-plugins) WITH_PLUGINS=0 ;;
        -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "install.sh: unknown option: $arg" >&2; exit 2 ;;
    esac
done

if [ -t 1 ]; then B=$(printf '\033[1m'); Y=$(printf '\033[33m'); R=$(printf '\033[31m'); N=$(printf '\033[0m')
else B=; Y=; R=; N=; fi
say()  { printf '%s==>%s %s\n' "$B" "$N" "$*"; }
note() { printf '    %s\n' "$*"; }
warn() { printf '%s warn:%s %s\n' "$Y" "$N" "$*" >&2; }
die()  { printf '%serror:%s %s\n' "$R" "$N" "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

# ---------------------------------------------------------------- platform
OS=linux
case $(uname -s) in
    Darwin) OS=mac ;;
    Linux)  if grep -qi microsoft /proc/version 2>/dev/null; then OS=wsl; fi ;;
    *) warn "untested OS $(uname -s); treating it as Linux" ;;
esac

PKG=
if [ "$OS" = mac ]; then
    # Homebrew may not be on PATH yet in a fresh shell (Apple Silicon).
    for d in /opt/homebrew/bin /usr/local/bin; do
        case ":$PATH:" in *":$d:"*) ;; *) [ -d "$d" ] && PATH=$d:$PATH ;; esac
    done
    export PATH
    have brew && PKG=brew
else
    for pm in apt-get dnf pacman zypper apk; do
        if have "$pm"; then PKG=$pm; break; fi
    done
fi

# pkgname <tool>: the package that provides <tool> for $PKG
pkgname() {
    case "$PKG:$1" in
        *:nvim)         echo neovim ;;
        *:rg)           echo ripgrep ;;
        brew:tree-sitter) echo tree-sitter-cli ;;
        apt-get:cc)     echo build-essential ;;
        dnf:cc|zypper:cc) echo gcc ;;
        pacman:cc)      echo base-devel ;;
        apk:cc)         echo build-base ;;
        brew:cc)        echo "(xcode-select --install)" ;;
        apt-get:python3-venv) echo python3-venv ;;
        *:python3-venv) echo python3 ;;
        *)              echo "$1" ;;
    esac
}

install_hint() {
    local pkgs=
    for t in "$@"; do
        p=$(pkgname "$t")
        case $p in "("*) note "$t: $p"; continue ;; esac
        pkgs="$pkgs $p"
    done
    [ -n "$pkgs" ] || return 0
    case $PKG in
        brew)    note "brew install$pkgs" ;;
        apt-get) note "sudo apt-get update && sudo apt-get install -y$pkgs" ;;
        dnf)     note "sudo dnf install -y$pkgs" ;;
        pacman)  note "sudo pacman -S --needed$pkgs" ;;
        zypper)  note "sudo zypper install -y$pkgs" ;;
        apk)     note "sudo apk add$pkgs" ;;
        *)       if [ "$OS" = mac ]; then
                     note "install Homebrew first: https://brew.sh, then: brew install$pkgs"
                 else note "install with your package manager:$pkgs"; fi ;;
    esac
}

# ver_ge <have> <want>: dotted version compare
ver_ge() {
    awk -v a="$1" -v b="$2" 'BEGIN {
        na = split(a, x, "."); nb = split(b, y, ".")
        for (i = 1; i <= (na > nb ? na : nb); i++) {
            if (x[i] + 0 > y[i] + 0) exit 0
            if (x[i] + 0 < y[i] + 0) exit 1
        }
        exit 0 }'
}

say "Platform: $OS${PKG:+ (package manager: $PKG)}"

# ----------------------------------------------------------- prerequisites
missing=
for t in git zsh tmux nvim; do have "$t" || missing="$missing $t"; done
if [ -n "$missing" ]; then
    warn "required tools missing:$missing"
    # shellcheck disable=SC2086 # split into words on purpose
    install_hint $missing
    if [ "$PKG" = apt-get ] && case " $missing " in *" nvim "*) true ;; *) false ;; esac; then
        note "apt's neovim is too old on Ubuntu 24.04; use the release tarball instead:"
        note "https://github.com/neovim/neovim/blob/master/INSTALL.md#linux"
    fi
    die "install the tools above, then run install.sh again"
fi

nv=$(nvim --version | sed -n '1s/^NVIM v\([0-9][0-9.]*\).*/\1/p')
ver_ge "$nv" 0.11 || die "nvim $nv is too old: the locked plugins need 0.11 or newer"
tv=$(tmux -V | sed 's/^tmux \([0-9.]*\).*/\1/')
ver_ge "$tv" 3.2 || die "tmux $tv is too old: tmux.conf needs 3.2 or newer"

recommended=
have cc || have clang || have gcc || recommended="$recommended cc"     # treesitter parsers
have rg || recommended="$recommended rg"                               # telescope live_grep
have unzip || recommended="$recommended unzip"                         # mason downloads
have python3 && python3 -c 'import ensurepip, venv' 2>/dev/null \
    || recommended="$recommended python3-venv"                         # coq.nvim
if [ -n "$recommended" ]; then
    warn "recommended tools missing:$recommended (the config runs without them, with less)"
    # shellcheck disable=SC2086
    install_hint $recommended
fi

# ------------------------------------------------------------------- links
# resolve <path>: physical path of an existing file or directory
resolve() {
    if [ -d "$1" ]; then (cd -P "$1" && pwd -P); return; fi
    local p=$1 l
    while [ -L "$p" ]; do
        l=$(readlink "$p")
        case $l in /*) p=$l ;; *) p=$(dirname "$p")/$l ;; esac
    done
    [ -e "$p" ] || return 1
    echo "$(cd -P "$(dirname "$p")" && pwd -P)/$(basename "$p")"
}

# adopt_extras <known lines file> <live file>: print the paragraphs of the live file
# that carry a non-comment line the repo file lacks. Lines are compared with
# surrounding whitespace trimmed; paragraphs are split on blank lines. Stock
# template comments and lines the repo already has drop out, while blocks
# that tool installers appended (nvm, PATH edits, aliases) survive whole.
adopt_extras() {
    awk '
        function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
        function flush(   i, t, keep) {
            for (i = 1; i <= n; i++) {
                t = trim(buf[i])
                if (t != "" && t !~ /^#/ && !(t in known)) { keep = 1; break }
            }
            if (keep) { if (out++) print ""; for (i = 1; i <= n; i++) print buf[i] }
            n = 0
        }
        NR == FNR { t = trim($0); if (t != "") known[t] = 1; next }
        /^[ \t\r]*$/ { flush(); next }
        { buf[++n] = $0 }
        END { flush() }
    ' "$1" "$2"
}

# history_of <repo file>: every committed version of it, concatenated. Lines
# that were in the repo once are retired repo content, not local additions.
history_of() {
    local rel=${1#"$DOTFILES"/} c
    git -C "$DOTFILES" log --format=%H -- "$rel" 2>/dev/null | while read -r c; do
        git -C "$DOTFILES" show "$c:$rel" 2>/dev/null
    done
}

# adopt <repo file> <live file> <local file> <syntax check cmd or ""> [history]
# With "history", lines from older committed versions of the repo file count
# as known too. Used for tmux, whose old lines (pbcopy, the old TPM path)
# would override the new ones; not for zsh, where this change moved private
# blocks out of the tracked file and they must survive in .zshrc.local.
adopt() {
    local extras known
    known=$(mktemp "${TMPDIR:-/tmp}/dotfiles-known.XXXXXX")
    cat "$1" > "$known"
    [ "${5:-}" = history ] && history_of "$1" >> "$known"
    extras=$(adopt_extras "$known" "$2")
    rm -f "$known"
    [ -n "$extras" ] || { note "nothing in $2 beyond the repo's copy"; return 0; }
    if [ -n "$4" ]; then
        if ! printf '%s\n' "$extras" | $4 >/dev/null 2>&1; then
            warn "the lines kept from $2 do not parse on their own; not adopting them."
            warn "merge them by hand from the backup into $3"
            return 0
        fi
    fi
    local sep=
    [ -s "$3" ] && sep=1
    {
        [ -n "$sep" ] && echo
        echo "# --- adopted by install.sh on $STAMP from $2"
        printf '%s\n' "$extras"
    } >> "$3"
    chmod 600 "$3"
    note "moved $(printf '%s\n' "$extras" | grep -c .) lines from $2 into $3"
}

backup() {
    local b="$1.pre-dotfiles.$STAMP"
    mv "$1" "$b"
    note "backed up $1 -> $b"
}

# link <repo path> <target> [kind]: make <target> a symlink to <repo path>.
# kind is zshrc or tmux: what to adopt from a drifted file before replacing it.
link() {
    local src=$DOTFILES/$1 dst=$2 kind=${3:-}
    if [ -L "$dst" ] && [ "$(resolve "$dst" 2>/dev/null)" = "$(resolve "$src")" ]; then
        note "ok      $dst"
        return 0
    fi
    mkdir -p "$(dirname "$dst")"
    if [ -L "$dst" ]; then
        backup "$dst"                              # link to somewhere else
    elif [ -f "$dst" ]; then
        if cmp -s "$dst" "$src"; then
            rm "$dst"                              # identical copy
        else
            say "$dst has drifted from the repo"
            case $kind in
                zshrc) adopt "$src" "$dst" "$ZDOT/.zshrc.local" "zsh -n" ;;
            esac
            backup "$dst"
        fi
    elif [ -d "$dst" ]; then
        say "$dst is a real directory, not a link"
        case $kind in
            tmux) [ -f "$dst/tmux.conf" ] && \
                adopt "$src/tmux.conf" "$dst/tmux.conf" "$src/tmux.local.conf" "" history ;;
        esac
        backup "$dst"
    elif [ -e "$dst" ]; then
        backup "$dst"
    fi
    ln -s "$src" "$dst"
    note "linked  $dst -> $src"
}

say "Linking"
link zsh/.zshrc "$ZDOT/.zshrc" zshrc
link tmux/.config/tmux "$CONFIG_HOME/tmux" tmux
link nvim/.config/nvim "$CONFIG_HOME/nvim"
if have kitty || [ -d /Applications/kitty.app ]; then
    link kitty/.config/kitty "$CONFIG_HOME/kitty"
fi

# tmux reads ~/.tmux.conf in preference to ~/.config/tmux/tmux.conf, so an
# old one (the usual macOS layout) would hide this config.
if [ -e "$HOME/.tmux.conf" ] || [ -L "$HOME/.tmux.conf" ]; then
    say "$HOME/.tmux.conf would shadow ~/.config/tmux/tmux.conf"
    [ -f "$HOME/.tmux.conf" ] && adopt "$DOTFILES/tmux/.config/tmux/tmux.conf" \
        "$HOME/.tmux.conf" "$DOTFILES/tmux/.config/tmux/tmux.local.conf" "" history
    backup "$HOME/.tmux.conf"
fi

# Untracked local files start as their commented examples.
for pair in "zsh/.zshrc.local.example:$ZDOT/.zshrc.local" \
            "tmux/.config/tmux/tmux.local.conf.example:$DOTFILES/tmux/.config/tmux/tmux.local.conf"; do
    ex=$DOTFILES/${pair%%:*}; lf=${pair#*:}
    if [ ! -e "$lf" ]; then
        cp "$ex" "$lf"; chmod 600 "$lf"
        note "created $lf from its example"
    fi
done

if [ "$WITH_PLUGINS" = 0 ]; then
    say "Skipping plugin downloads (--no-plugins)"
    exit 0
fi

# ----------------------------------------------------------------- plugins
# clone <url> <dir>: shallow clone unless it is already there
clone() {
    if [ -d "$2/.git" ]; then note "ok      $2"; return 0; fi
    [ -e "$2" ] && backup "$2"
    git clone --quiet --depth=1 "$1" "$2"
    note "cloned  $2"
}

say "oh-my-zsh and its custom plugins"
# Cloned directly rather than through the oh-my-zsh installer, which would
# replace ~/.zshrc and change the login shell.
OMZ=$HOME/.oh-my-zsh
clone https://github.com/ohmyzsh/ohmyzsh.git "$OMZ"
clone https://github.com/zsh-users/zsh-autosuggestions "$OMZ/custom/plugins/zsh-autosuggestions"
clone https://github.com/zsh-users/zsh-syntax-highlighting "$OMZ/custom/plugins/zsh-syntax-highlighting"

say "tmux plugins (TPM)"
TMUX_DIR=$DOTFILES/tmux/.config/tmux
clone https://github.com/tmux-plugins/tpm "$TMUX_DIR/plugins/tpm"
# TPM asks a tmux server where plugins go; give it a private, throwaway one
# so a running session is left alone.
(
    sock=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-tmux.XXXXXX")
    export TMUX_TMPDIR=$sock
    unset TMUX
    trap 'tmux kill-server 2>/dev/null; rm -rf "$sock"' EXIT
    tmux -f "$CONFIG_HOME/tmux/tmux.conf" start-server 2>/dev/null || true
    "$TMUX_DIR/plugins/tpm/bin/install_plugins" | sed 's/^/    /'
)

say "Tools in ~/.local/bin"
# fzf-lua needs fzf >= 0.52.1 (Ubuntu 24.04 apt has 0.44) and nvim-treesitter
# needs the tree-sitter CLI >= 0.26.1 (not in apt). Pinned release binaries,
# checked against the sha256 GitHub publishes for each asset.
BIN=$HOME/.local/bin
case ":$PATH:" in *":$BIN:"*) ;; *) PATH=$BIN:$PATH; export PATH ;; esac

sha256() {
    if have sha256sum; then sha256sum "$1" | cut -d' ' -f1
    else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# fetch_bin <name> <version> <min version> <url> <sha256> <tar|gz>
fetch_bin() {
    local name=$1 ver=$2 min=$3 url=$4 sum=$5 kind=$6 cur tmp
    if [ -x "$BIN/$name" ]; then
        cur=$("$BIN/$name" --version 2>/dev/null | sed -n '1s/^[^0-9]*\([0-9][0-9.]*\).*/\1/p')
        if [ -n "$cur" ] && ver_ge "$cur" "$min"; then note "ok      $BIN/$name $cur"; return 0; fi
    fi
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-bin.XXXXXX")
    if ! curl -fsSL -o "$tmp/dl" "$url"; then
        warn "could not download $name from $url"; rm -rf "$tmp"; return 0
    fi
    if [ "$(sha256 "$tmp/dl")" != "$sum" ]; then
        warn "$name download does not match its pinned sha256; not installing it"; rm -rf "$tmp"; return 0
    fi
    mkdir -p "$BIN"
    case $kind in
        tar) tar -xzf "$tmp/dl" -C "$tmp" "$name" && mv "$tmp/$name" "$BIN/$name" ;;
        gz)  gunzip -c "$tmp/dl" > "$BIN/$name" ;;
    esac
    chmod 755 "$BIN/$name"
    rm -rf "$tmp"
    note "installed $BIN/$name $ver"
}

if [ "$OS" = mac ]; then
    for t in fzf tree-sitter; do
        have "$t" || { warn "$t is missing"; install_hint "$t"; }
    done
else
    case $(uname -m) in
        x86_64|amd64)  FZF_ARCH=amd64; TS_ARCH=x64
            FZF_SUM=0d6640f83582d991cf429754baad64b07e3a4e439a6019670f4b91da1314141c
            TS_SUM=7ed56d152c52437397b9fcaa43cf341f49933cecc1ca291843f0d347c6e2cb3a ;;
        aarch64|arm64) FZF_ARCH=arm64; TS_ARCH=arm64
            FZF_SUM=bd0717badb6a5620387e014bb94209aac4d9eab6ab77b5348eabb0833aeb4d59
            TS_SUM=34fcc5c4fa7bdd2058a2a45a03b6eb9a49b03a93b6d52ec750f99b1516d98d33 ;;
        *) FZF_ARCH= ;;
    esac
    if [ -n "$FZF_ARCH" ]; then
        fetch_bin fzf 0.75.0 0.52.1 \
            "https://github.com/junegunn/fzf/releases/download/v0.75.0/fzf-0.75.0-linux_$FZF_ARCH.tar.gz" \
            "$FZF_SUM" tar
        fetch_bin tree-sitter 0.27.2 0.26.1 \
            "https://github.com/tree-sitter/tree-sitter/releases/download/v0.27.2/tree-sitter-linux-$TS_ARCH.gz" \
            "$TS_SUM" gz
    else
        warn "no pinned fzf/tree-sitter binaries for $(uname -m); install fzf >= 0.52.1 and tree-sitter >= 0.26.1"
    fi
fi

say "nvim plugins (pinned by lazy-lock.json)"
# init.lua bootstraps lazy.nvim; restore checks every plugin out at the
# commit in the committed lockfile.
nvim --headless "+Lazy! restore" +qa 2>&1 \
    | grep -iE 'error|fail' | sed 's/^/    /' || true
nvim --headless -S "$DOTFILES/scripts/nvim-bootstrap.lua" +qa 2>&1 \
    | grep -E '^    ' || true

# coq.nvim builds its own Python venv (what :COQdeps does, without a UI).
COQ=${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy/coq.nvim
if [ -d "$COQ" ] && [ ! -x "$COQ/.vars/runtime/bin/python3" ]; then
    if (cd "$COQ" && PYTHONSAFEPATH=1 PYTHONPATH="$COQ" python3 -s -u -m coq deps) >/dev/null 2>&1; then
        note "coq.nvim dependencies installed"
    else
        warn "coq.nvim dependencies failed (needs python3 with venv); run :COQdeps in nvim"
    fi
fi

# Language servers, linters and formatters pinned in nvim's lua/config/tools.lua.
# Only when their prerequisites are present: install-tools.sh would otherwise
# sudo-install them, and this script never runs sudo.
say "Language servers and tools (pinned by lua/config/tools.lua)"
TOOLS=$DOTFILES/nvim/.config/nvim/scripts/install-tools.sh
if "$TOOLS" --check >/dev/null 2>&1; then
    tlog=$(mktemp "${TMPDIR:-/tmp}/dotfiles-tools.XXXXXX")
    if "$TOOLS" >"$tlog" 2>&1; then
        note "ok      $(sed -n 's/^pinned: //p' "$tlog" | wc -w | tr -d ' ') pinned packages"
        rm -f "$tlog"
    else
        warn "install-tools.sh failed; its output is in $tlog"
    fi
else
    warn "skipped: $("$TOOLS" --check 2>&1 | grep -iE 'missing|not found' | head -2 | tr '\n' ' ')"
    note "fix that, then run: $TOOLS"
fi

# ------------------------------------------------------------------ finish
say "Done"
case ${SHELL:-} in
    */zsh) ;;
    *) note "your login shell is ${SHELL:-unknown}; switch with: chsh -s \"$(command -v zsh)\"" ;;
esac
note "machine-specific settings and secrets: $ZDOT/.zshrc.local and $TMUX_DIR/tmux.local.conf"
