# ~/.profile: executed by the command interpreter for login shells.
# This file is not read by bash(1), if ~/.bash_profile or ~/.bash_login
# exists.
# see /usr/share/doc/bash/examples/startup-files for examples.
# the files are located in the bash-doc package.

# if running bash
if [ -n "$BASH_VERSION" ]; then
    # include .bashrc if it exists
    if [ -f "$HOME/.bashrc" ]; then
        . "$HOME/.bashrc"
    fi
fi

# set PATH so it includes user's private bin if it exists
if [ -d "$HOME/bin" ] ; then
    PATH="$HOME/bin:$PATH"
fi

# set PATH so it includes user's private bin if it exists
if [ -d "$HOME/.local/bin" ] ; then
    PATH="$HOME/.local/bin:$PATH"
fi

# helpful macros

findfile() {
    if [ -z "$1" ]; then
        echo "Usage: findfile <filename-pattern>"
        echo "Example: findfile '*.log'  or  findfile 'config*.yml'"
        return 1
    fi

    find . -type f -name "$1" 2>/dev/null
}

findstr() {
    if [ -z "$1" ]; then
        echo "Usage: findstr <search-text>"
        return 1
    fi

    grep -RIn --color=auto "$1" .
}

# claude code backend switcher - ccb()

. ~/.local/bin/ccb.sh

# LM Studio
# The server address and key are not stored in this file. The sandbox tool
# writes them to ~/.sandbox/env each time the container starts.
[ -f ~/.sandbox/env ] && . ~/.sandbox/env

# friendly aliases
alias dir='ls -la'
alias md='mkdir'
alias ps='ps -fa'

# python
venv() { [ ! -d .venv ] && python -m venv .venv; source .venv/bin/activate; }

# claude
export COLORTERM=truecolor
