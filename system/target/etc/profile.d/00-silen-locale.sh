if [ -r /etc/locale.conf ]; then
    . /etc/locale.conf
    export LANG LANGUAGE
fi
