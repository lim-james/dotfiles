# oh-my-zsh lives here; install.sh clones it (and the two custom plugins).
export ZSH="$HOME/.oh-my-zsh"

ZSH_THEME="robbyrussell"

# macOS on Apple Silicon: Homebrew lives in /opt/homebrew, off the default
# PATH. Same effect as `brew shellenv` without forking brew on every shell.
if [[ $OSTYPE == darwin* && -z $HOMEBREW_PREFIX && -x /opt/homebrew/bin/brew ]]; then
    export HOMEBREW_PREFIX=/opt/homebrew HOMEBREW_CELLAR=/opt/homebrew/Cellar HOMEBREW_REPOSITORY=/opt/homebrew
    path=(/opt/homebrew/bin /opt/homebrew/sbin $path)
fi

plugins=(
    git
    zsh-autosuggestions
    zsh-syntax-highlighting
    vi-mode
)

if [[ -r $ZSH/oh-my-zsh.sh ]]; then
    source $ZSH/oh-my-zsh.sh
else
    print -u2 "zshrc: oh-my-zsh not found at $ZSH (run install.sh in the dotfiles repo)"
fi

# vi-mode: no text indicator, the cursor shape shows the mode.
MODE_INDICATOR=""
INSERT_MODE_INDICATOR=""
VI_MODE_SET_CURSOR=true

# Keep PATH free of duplicates, whichever file adds an entry.
typeset -U path PATH
export PATH="$PATH:$HOME/.local/bin"

# Start the tmux server (exit-empty off + continuum restore brings sessions back).
if (( $+commands[tmux] )); then
    if [ -z "$TMUX" ]; then
      tmux start-server
    fi
fi

# Go
if [[ -d $HOME/.local/go/bin || -d $HOME/go/bin ]]; then
    export PATH="$HOME/.local/go/bin:$HOME/go/bin:$PATH"
fi

# Machine-specific settings and secrets, not in git (see zsh/.zshrc.local.example).
if [[ -r ${ZDOTDIR:-$HOME}/.zshrc.local ]]; then
    source ${ZDOTDIR:-$HOME}/.zshrc.local
fi
