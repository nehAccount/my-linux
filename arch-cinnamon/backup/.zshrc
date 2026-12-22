# pywall colors
(cat ~/.cache/wal/sequences &)

# fastfetch template
#if [[ -o interactive ]]; then
    # fastfetch --config examples/12
    # fastfetch
#fi
#################################################################
# PATH
export PATH=$HOME/bin:/usr/local/bin:/snap/bin:/opt/bin:$PATH

# PLUGINS DIR
export PLUGINS=/usr/share/zsh/plugins

# History file location
export HISTFILE=~/.zsh_history

# How many commands zsh will load to memory.
export HISTSIZE=3000

# How many commands history will save on file.
export SAVEHIST=3000

# History won't save duplicates.
setopt HIST_IGNORE_ALL_DUPS

# History won't show duplicates on search.
setopt HIST_FIND_NO_DUPS

# CACHE
ZSH_CACHE_DIR=$HOME/.cache/zsh
#################################################################

# HISTORY SEARCH: ↑/↓ list only the commands that start with what is typed
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search   '^[OA' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search '^[OB' down-line-or-beginning-search

# FZF: Ctrl+R searches the history, Ctrl+T files, Alt+C folders
command -v fzf > /dev/null && source <(fzf --zsh)

# plugins
source $PLUGINS/zsh-autosuggestions/zsh-autosuggestions.zsh
source $PLUGINS/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
# source $PLUGINS/zsh-autocomplete/zsh-autocomplete.plugin.zsh

# disable underline for syntax highlighting
(( ${+ZSH_HIGHLIGHT_STYLES} )) || typeset -A ZSH_HIGHLIGHT_STYLES
ZSH_HIGHLIGHT_STYLES[path]=none
ZSH_HIGHLIGHT_STYLES[path_prefix]=none

# ALIASES
alias cleanup='~/.local/share/cinnamon/my-scripts/cleanup.sh'
alias update-all='~/.local/share/cinnamon/my-scripts/update-all.sh'
alias set-theme='~/.local/share/cinnamon/my-scripts/set-theme.sh'
alias mint-theme='~/.local/share/cinnamon/my-scripts/mint-theme.sh'
#alias switch-theme='~/.local/share/cinnamon/my-scripts/switch-theme.sh'
alias home='cd ~'
alias hh='cd ~'
alias lsa='ls -lah --color=auto --group-directories-first'
alias l='ls -lah --color=auto --group-directories-first'
alias ll='ls -lh --color=auto --group-directories-first'
alias la='ls -lAh --color=auto --group-directories-first'
alias conf='zeditor ~/.config'
alias codex-free='CODEX_HOME="$HOME/.codex-free" codex'
alias kde-wal='cd ~/PhpstormProjects/my-linux/kde && sh kde-wal.sh'
# DEEPSEEK
alias codex-deepseek='CODEX_HOME="$HOME/.codex-deepseek" codex'
alias deepseek='codewhale --verbosity concise'
# enable delete key
bindkey "^[[3~" delete-char

# load starship last
eval "$(starship init zsh)"

# NVM (Node Version Manager)
# export NVM_DIR="$HOME/.nvm"
# [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
# [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

# Added by LM Studio CLI (lms)
# export PATH="$PATH:/home/nermin/.lmstudio/bin"
# End of LM Studio CLI section

# ssh-agent shared socket (Codewhale + shell)
export SSH_AUTH_SOCK="${SSH_AUTH_SOCK:-/home/nermin/.codewhale-agent/agent.sock}"
if [ ! -S "$SSH_AUTH_SOCK" ]; then
  ${commands[ssh-agent]:-ssh-agent} -a "$SSH_AUTH_SOCK" >/dev/null 2>&1
fi
