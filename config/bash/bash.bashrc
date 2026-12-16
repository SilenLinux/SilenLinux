[[ $- == *i* ]] || return

if [[ -r /etc/profile.d/bash_completion.sh ]]; then
    . /etc/profile.d/bash_completion.sh
fi

if [[ ! -v PS1 || $PS1 == '\s-\v\$ ' ]]; then
    if [[ -t 2 && -n ${TERM:-} && $TERM != dumb && ! -v NO_COLOR ]]; then
        PS1='\[\e[94m\]\u@\h\[\e[0m\]:\[\e[36m\]\w\[\e[0m\]\$ '
    else
        PS1='\u@\h:\w\$ '
    fi
fi
