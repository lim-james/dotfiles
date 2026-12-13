# dotfiles

zsh (oh-my-zsh), tmux (TPM) and Neovim (lazy.nvim) config for Linux, WSL2 and macOS.

## Install

```sh
git clone https://github.com/lim-james/dotfiles.git ~/dotfiles
~/dotfiles/install.sh
```

`install.sh` is safe to re-run. It:

- symlinks `~/.zshrc`, `~/.config/tmux` and `~/.config/nvim` (and `~/.config/kitty` if kitty is installed) into this repo;
- backs up any existing file it would replace as `<name>.pre-dotfiles.<timestamp>`, and moves lines that only the old file had into the local files below;
- clones oh-my-zsh, zsh-autosuggestions and zsh-syntax-highlighting, and TPM, then installs the tmux plugins;
- installs the Neovim plugins at the commits in `lazy-lock.json`, waits for the treesitter parsers and mason packages, and builds coq.nvim's Python environment.

`install.sh --no-plugins` only does the links.

## Needed first

| Tool | Why | Ubuntu / WSL2 | macOS |
|---|---|---|---|
| git, zsh, tmux ≥ 3.2 | required | `sudo apt-get install -y git zsh tmux` | `brew install git tmux` (zsh ships with macOS) |
| nvim ≥ 0.11 | required | apt's is too old; use the [release tarball](https://github.com/neovim/neovim/blob/master/INSTALL.md#linux) | `brew install neovim` |
| C compiler | treesitter parsers | `build-essential` | `xcode-select --install` |
| ripgrep | telescope live grep | `ripgrep` | `ripgrep` |
| unzip | mason downloads | `unzip` | (built in) |
| python3 with venv | coq.nvim completion | `python3-venv` | (built in) |

The installer checks these and prints the install command for your package manager.
Then make zsh your login shell: `chsh -s "$(command -v zsh)"`.

## Machine-specific settings and secrets

These files are never committed. Each starts as a copy of its tracked example:

- `~/.zshrc.local` (example: `zsh/.zshrc.local.example`): hosts, lab machines, database shortcuts, tool-installer lines (nvm, CA bundles). `~/.zshrc` sources it last.
- `tmux/.config/tmux/tmux.local.conf` (example: `tmux.local.conf.example`): extra bindings, such as the ones tool installers add. Sourced before the plugins load.

## Clipboard

tmux copy-mode `y` goes to the system clipboard: `pbcopy` on macOS, `clip.exe` on WSL (converted to UTF-16 so non-ASCII text survives), `wl-copy` or `xclip` on Linux desktops.
