#!/usr/bin/env bash

# Приколюхи для удобного монтирования серваков и редача файлов в vscode
SSHFS_BASE=$HOME/mnt/server

#? Мультиплексирование SSH: автокомплит дёргает ssh на каждый таб, без этого
#? каждый раз новое рукопожатие. ControlMaster держит один сокет, ControlPersist
#? оставляет мастер живым ещё N секунд после последнего соединения.
SSH_MUX_DIR="${XDG_RUNTIME_DIR:-/tmp}/ssh-mux"
ssh_mux() {
    mkdir -p "$SSH_MUX_DIR" 2>/dev/null
    ssh -o ControlMaster=auto -o ControlPath="$SSH_MUX_DIR/%C" -o ControlPersist=60 "$@"
}

_ssh_config_hosts() {
    grep -E '^Host ' ~/.ssh/config | awk '{print $2}'
}

# ssh (m)ount
sshm() {
    local host=$1 subpath=$2
    local mnt=$SSHFS_BASE/$host
    mkdir -p "$mnt" || return 1
    if ! mount | grep -q " $mnt "; then
        sshfs "$host:/" "$mnt" -o reconnect,ServerAliveInterval=15 \
            || { echo "sshfs failed"; return 1; }
    fi
    if [[ -n $subpath ]]; then
        code "$mnt$subpath"
    else
        dolphin "$mnt" &>/dev/null &
    fi
}

_sshm() {
    if (( CURRENT == 2 )); then
        local -a hosts
        hosts=(${(f)"$(_ssh_config_hosts)"})
        _describe 'host' hosts
    elif (( CURRENT == 3 )); then
        local host=${words[2]}
        local cur=${words[3]}
        local dir
        if [[ $cur == */* ]]; then
            dir=${cur%/*}/
        else
            dir=/
        fi
        local -a entries
        entries=(${(f)"$(ssh_mux -o BatchMode=yes "$host" "ls -1p ${dir} 2>/dev/null" 2>/dev/null)"})
        local -a dirs files
        local e
        for e in $entries; do
            if [[ $e == */ ]]; then
                dirs+=("${dir}${e}")
            else
                files+=("${dir}${e}")
            fi
        done
        compadd -S '' -- $dirs
        compadd -- $files
    fi
}
compdef _sshm sshm

# ssh (u)nmount
sshu() {
    local mnt found=0
    for mnt in "$SSHFS_BASE"/*(N/); do
        if mount | grep -q " $mnt .*fuse\.sshfs"; then
            if fusermount -u "$mnt" 2>/dev/null || umount "$mnt" 2>/dev/null; then
                echo "unmounted: $mnt"
                rmdir "$mnt" 2>/dev/null
            else
                echo "failed to unmount: $mnt (opened in app?)"
            fi
            found=1
        elif mount | grep -q " $mnt "; then
            echo "skip: $mnt (не sshfs, не трогаю)"
        else
            rmdir "$mnt" 2>/dev/null
        fi
    done
    (( found )) || echo "Nothing to unmount"
}
# ssh (c)onnect
sshc() {
    local service=org.keepassxc.KeePassXC.MainWindow object=/org/freedesktop/secrets
    busctl --user --timeout=infinity --quiet call "$service" "$object" org.freedesktop.Secret.Service SearchItems 'a{ss}' 1 application sshc &&
        [[ $(busctl --user get-property "$service" "$object/aliases/default" org.freedesktop.Secret.Collection Locked) == 'b false' ]] &&
        ssh "$@"
}
_sshc() {
    local -a hosts
    hosts=(${(f)"$(_ssh_config_hosts)"})
    _describe 'host' hosts
}

compdef _sshc sshc

# ssh (i)nit — завести новый сервер «под ключ»:
#?   sshi user@ip <name> [key]
#?   1) копирует публичный ключ на сервер (ssh-copy-id, спросит пароль сервера),
#?   2) дописывает Host в ~/.ssh/config,
#?   3) опционально отключает парольный вход на сервере (спросит подтверждение).
#? key — имя ключа в ~/.ssh (по умолчанию id_rsa).
sshi() {
    emulate -L zsh
    local target=$1 name=$2 key=${3:-id_rsa}
    if [[ -z $target || -z $name ]]; then
        echo "usage: sshi user@ip <name> [key]" >&2
        return 1
    fi
    local user=${target%@*} ip=${target##*@}
    if [[ $target != *@* || -z $user || -z $ip ]]; then
        echo "sshi: первый аргумент должен быть в формате user@ip" >&2
        return 1
    fi

    local priv="$HOME/.ssh/$key" pub="$HOME/.ssh/$key.pub"
    if [[ ! -f $priv || ! -f $pub ]]; then
        echo "sshi: нет ключа $priv(.pub). Создай: ssh-keygen -t ed25519 -f $priv" >&2
        return 1
    fi

    local cfg="$HOME/.ssh/config"
    [[ -d "$HOME/.ssh" ]] || { mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"; }
    [[ -f $cfg ]] || { touch "$cfg" && chmod 600 "$cfg"; }
    if awk -v n="$name" '
        tolower($1)=="host" { for (i=2;i<=NF;i++) if ($i==n) { found=1; exit } }
        END { exit !found }
    ' "$cfg"; then
        echo "sshi: Host '$name' уже есть в $cfg — отменяю, чтобы не плодить дубли" >&2
        return 1
    fi

    echo ":: 1/3 копирую ключ $key.pub на $target (введи пароль сервера)"
    ssh-copy-id -i "$pub" "$target" || { echo "sshi: ssh-copy-id не сработал" >&2; return 1; }

    echo ":: 2/3 пишу Host '$name' в $cfg"
    cat >> "$cfg" <<EOF

Host $name
    HostName $ip
    User $user
    IdentityFile ~/.ssh/$key
    IdentitiesOnly yes
EOF

    echo ":: 3/3 Отключение парольного входа на сервере (опционально)"
    local ans
    read "ans?Отключить парольный вход на '$name'? Убедись, что заходишь по ключу! [y/N] "
    if [[ ${ans:l} == y* ]]; then
        if ssh -t "$name" "echo 'PasswordAuthentication no' | sudo tee /etc/ssh/sshd_config.d/00-disable-password.conf && sudo service ssh restart"; then
            echo ":: парольный вход отключён"
        else
            echo "sshi: не удалось отключить пароль" >&2
            return 1
        fi
    else
        echo ":: пропускаю, пароль оставлен включённым"
    fi
    echo ":: готово → ssh $name"
}