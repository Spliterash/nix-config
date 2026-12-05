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
_ssh_unlock() {
    local service=org.keepassxc.KeePassXC.MainWindow object=/org/freedesktop/secrets
    busctl --user --timeout=infinity --quiet call "$service" "$object" org.freedesktop.Secret.Service SearchItems 'a{ss}' 1 application sshc &&
        [[ $(busctl --user get-property "$service" "$object/aliases/default" org.freedesktop.Secret.Collection Locked) == 'b false' ]]
}

# ssh (c)onnect
sshc() {
    _ssh_unlock && ssh "$@"
}
_sshc() {
    local -a hosts
    hosts=(${(f)"$(_ssh_config_hosts)"})
    _describe 'host' hosts
}

compdef _sshc sshc

# ssh (i)nit — завести новый сервер «под ключ»:
#?   sshi [--auth-key SHA256:...] user@ip <name> [SHA256:...]
#?   1) разблокирует KeePassXC и копирует выбранный публичный ключ из ssh-agent,
#?   2) сохраняет публичный ключ и дописывает Host в ~/.ssh/config,
#?   3) опционально отключает парольный вход на сервере (спросит подтверждение).
#? Если в агенте несколько ключей и отпечаток не задан, открывает fzf.
#? Установка: один вход по паролю либо по уже разрешённому ключу --auth-key.
sshi() {
    emulate -L zsh
    local auth_key
    if [[ $1 == --auth-key && -n $2 ]]; then
        auth_key=$2
        shift 2
    fi
    local target=$1 name=$2 fingerprint=$3
    if [[ -z $target || -z $name || $# -gt 3 ]]; then
        echo 'usage: sshi [--auth-key SHA256:...] user@ip <name> [SHA256:...]' >&2
        return 1
    fi
    local user=${target%@*} ip=${target##*@}
    if [[ $target != *@* || -z $user || -z $ip || $user == -* || $ip == -* ||
          $user == *[^a-zA-Z0-9_.-]* || $ip == *[^a-zA-Z0-9_.:-]* ]]; then
        echo "sshi: первый аргумент должен быть в формате user@ip" >&2
        return 1
    fi

    if [[ $name == -* || $name == *[^a-zA-Z0-9_.-]* ]]; then
        echo 'sshi: недопустимое имя Host' >&2
        return 1
    fi

    local cfg="$HOME/.ssh/config"
    [[ -d "$HOME/.ssh" ]] || { mkdir -m 700 -p "$HOME/.ssh" || return 1; }
    [[ -f $cfg ]] || { (umask 077; touch "$cfg") || return 1; }
    if awk -v n="$name" '
        tolower($1)=="host" { for (i=2;i<=NF;i++) if ($i==n) { found=1; exit } }
        END { exit !found }
    ' "$cfg"; then
        echo "sshi: Host '$name' уже есть в $cfg — отменяю, чтобы не плодить дубли" >&2
        return 1
    fi

    _ssh_unlock || { echo 'sshi: KeePassXC не разблокирован' >&2; return 1; }
    local identities identity details
    local -a choices
    local -A keys
    identities=$(ssh-add -L) || { echo 'sshi: нет ключей в ssh-agent; проверь SSH_AUTH_SOCK и настройку записи KeePassXC' >&2; return 1; }
    for identity in "${(@f)identities}"; do
        [[ ${identity%% *} == *-cert-v01@openssh.com ]] && continue
        details=$(ssh-keygen -l -E sha256 -f /dev/stdin <<< "$identity") || return 1
        keys[${${(s: :)details}[2]}]=$identity
        choices+=("$details")
    done
    if (( ! $#choices )); then
        echo 'sshi: в ssh-agent нет ключей, только сертификаты' >&2
        return 1
    fi
    if [[ -z $fingerprint ]]; then
        if (( $#choices == 1 )); then
            details=$choices[1]
        else
            details=$(printf '%s\n' "${choices[@]}" | fzf --no-multi --prompt='SSH key> ') || return 1
        fi
        fingerprint=${${(s: :)details}[2]}
    fi
    if [[ -z ${keys[$fingerprint]} ]]; then
        echo "sshi: ключ $fingerprint не найден в ssh-agent" >&2
        return 1
    fi
    if [[ -n $auth_key && -z ${keys[$auth_key]} ]]; then
        echo "sshi: ключ для входа $auth_key не найден в ssh-agent" >&2
        return 1
    fi

    local keyfile="Sync/SSH/keys/${fingerprint//\//_}.pub"
    local pub="$HOME/$keyfile"
    mkdir -p "${pub:h}" && print -r -- "${keys[$fingerprint]}" > "$pub" || return 1

    echo ":: 1/3 подключаюсь к $target для установки ключа $fingerprint"
    local -a ssh_opts=(-a -x -o ConnectTimeout=5 -o ConnectionAttempts=1 -o ControlPath=none -o BatchMode=no)
    local install_key='
        IFS= read -r key || exit 1
        blob=${key#* }
        blob=${blob%% *}
        umask 077
        dir=$HOME/.ssh
        file=$dir/authorized_keys
        mkdir -p "$dir" && touch "$file" || exit 1
        # Не добавляем копию без ограничений, если ключ уже записан с опциями.
        grep -Fq -- "$blob" "$file"
        case $? in
            0) exit 0 ;;
            1) printf "\n%s\n" "$key" >> "$file" || exit 1 ;;
            *) exit 1 ;;
        esac
        if command -v restorecon >/dev/null 2>&1; then
            restorecon -F "$dir" "$file"
        fi
    '
    if [[ -n $auth_key ]]; then
        ssh "${ssh_opts[@]}" -T -o PreferredAuthentications=publickey -o IdentitiesOnly=yes \
            -i =(print -r -- "${keys[$auth_key]}") -- "$target" "exec sh -c ${(qq)install_key}" < "$pub"
    else
        ssh "${ssh_opts[@]}" -T -o PreferredAuthentications=password -o NumberOfPasswordPrompts=1 \
            -- "$target" "exec sh -c ${(qq)install_key}" < "$pub"
    fi || { echo 'sshi: не удалось установить ключ' >&2; return 1; }

    echo ":: 2/3 пишу Host '$name' в $cfg"
    cat >> "$cfg" <<EOF || return 1

Host $name
    HostName $ip
    User $user
    IdentityFile ~/$keyfile
    IdentitiesOnly yes
EOF

    echo ":: 3/3 Отключение парольного входа на сервере (опционально)"
    local ans
    read "ans?Отключить парольный вход на '$name'? Убедись, что заходишь по ключу! [y/N] "
    if [[ ${ans:l} == y* ]]; then
        if ssh "${ssh_opts[@]}" -o PreferredAuthentications=publickey -o IdentitiesOnly=yes -i "$pub" -t -- "$name" "echo 'PasswordAuthentication no' | sudo tee /etc/ssh/sshd_config.d/00-disable-password.conf && sudo service ssh restart"; then
            echo ":: парольный вход отключён"
        else
            echo "sshi: не удалось отключить пароль" >&2
            return 1
        fi
    else
        echo ":: пропускаю, пароль оставлен включённым"
    fi
    echo ":: готово → sshc $name"
}