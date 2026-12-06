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
    awk 'tolower($1)=="host" { for (i=2;i<=NF;i++) if ($i !~ /[*?!]/) print $i }' ~/.ssh/config
}

# ssh (m)ount
sshm() {
    local host=$1 subpath=$2
    local mnt=$SSHFS_BASE/$host
    mkdir -p "$mnt" || return 1
    if ! mount | grep -q " $mnt "; then
        _ssh_unlock || return 1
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
        entries=(${(f)"$(ssh_mux -o BatchMode=yes "$host" "ls -1p ${(qq)dir} 2>/dev/null" 2>/dev/null)"})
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
#? KeePassXC — единственный источник ключей. Их публичные части выгружаются из агента
#? в tmpfs, а IdentityFile в ~/.ssh/config ссылается на файл по отпечатку
#? (/run/user/%i/ssh-keys/SHA256:….pub), поэтому ssh предлагает серверу ровно один ключ.
SSH_KEYS_DIR=/run/user/$UID/ssh-keys

_ssh_unlock() {
    local service=org.keepassxc.KeePassXC.MainWindow object=/org/freedesktop/secrets
    busctl --user --timeout=infinity --quiet call "$service" "$object" org.freedesktop.Secret.Service SearchItems 'a{ss}' 1 application sshc &&
        [[ $(busctl --user get-property "$service" "$object/aliases/default" org.freedesktop.Secret.Collection Locked) == 'b false' ]] ||
        { echo 'ssh: KeePassXC не разблокирован' >&2; return 1; }
    local identities identity fp
    identities=$(ssh-add -L) || { echo 'ssh: нет ключей в ssh-agent; проверь SSH_AUTH_SOCK и записи KeePassXC' >&2; return 1; }
    mkdir -m 700 -p "$SSH_KEYS_DIR" || return 1
    for identity in "${(@f)identities}"; do
        [[ ${identity%% *} == *-cert-v01@openssh.com ]] && continue
        fp=$(ssh-keygen -l -E sha256 -f /dev/stdin <<< "$identity") || return 1
        fp=${${(s: :)fp}[2]}
        print -r -- "$identity" > "$SSH_KEYS_DIR/${fp//\//_}.pub" || return 1
    done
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

#? Общее у sshi и ssha: проверка аргументов и разблокировка KeePassXC. Динамическая
#? область видимости zsh: заполняет local вызывающей функции user ip name opts.
_ssh_new_host() {
    local target=$1 cmd=${funcstack[2]} cfg=$HOME/.ssh/config
    name=$2 user=${target%@*} ip=${target##*@}
    if [[ $target != *@* || -z $user || -z $ip || $user == -* || $ip == -* ||
          $user == *[^a-zA-Z0-9_.-]* || $ip == *[^a-zA-Z0-9_.:-]* ]]; then
        echo "$cmd: первый аргумент должен быть в формате user@ip" >&2
        return 1
    fi
    if [[ -z $name || $name == -* || $name == *[^a-zA-Z0-9_.-]* ]]; then
        echo "$cmd: недопустимое имя Host" >&2
        return 1
    fi
    if [[ -e $cfg ]] && awk -v n="$name" '
        tolower($1)=="host" { for (i=2;i<=NF;i++) if ($i==n) { found=1; exit } }
        END { exit !found }
    ' "$cfg"; then
        echo "$cmd: Host '$name' уже есть в $cfg" >&2
        return 1
    fi

    _ssh_unlock || return 1
    # -F none: ни один Host * из config не добавит лишних ключей и опций.
    opts=(-F none -a -x -o ConnectTimeout=10 -o ConnectionAttempts=1)
}

# Выбор ключа агента в fzf (один — без вопроса); пишет fp вызывающей функции.
_ssh_pick_key() {
    fp=$(ssh-add -l -E sha256 | grep -v -- '-CERT)$' |
        fzf --no-multi --select-1 --exit-0 --prompt='SSH key> ') || return 1
    fp=${${(s: :)fp}[2]}
}

# Дописывает Host в config; переменные — из вызывающей функции, как у _ssh_new_host.
_ssh_write_host() {
    cat >> ~/.ssh/config <<EOF || return 1

Host $name
    HostName $ip
    User $user
    Port $port
    IdentityFile /run/user/%i/ssh-keys/${fp//\//_}.pub
    IdentitiesOnly yes
EOF
    echo ":: Host '$name' записан → sshc $name"
}

# ssh (i)nit — завести новый сервер «под ключ»: sshi user@ip <name>
#?   1) вход по init-паролю провайдера (только пароль, ключи не перебираются),
#?      установка выбранного в fzf ключа из KeePassXC;
#?   2) вход по этому ключу на 22: sshd слушает 22 и 2222, пароль выключен;
#?   3) вход по ключу на 2222: порт 22 закрывается. Если 2222 недоступен
#?      (фаервол провайдера), 22 остаётся и в config пишется Port 22.
sshi() {
    emulate -L zsh
    local user ip name fp port=2222
    local -a opts
    if (( $# != 2 )); then
        echo 'usage: sshi user@ip <name>' >&2
        return 1
    fi
    _ssh_new_host "$@" || return 1
    _ssh_pick_key || return 1
    local key=$SSH_KEYS_DIR/${fp//\//_}.pub
    local -a by_key=(-o PreferredAuthentications=publickey -o IdentitiesOnly=yes -i "$key")
    local install_key='
        IFS= read -r key || exit 1
        blob=${key#* }; blob=${blob%% *}
        umask 077
        mkdir -p ~/.ssh && touch ~/.ssh/authorized_keys || exit 1
        # Не добавляем копию без ограничений, если ключ уже записан с опциями.
        grep -Fq -- "$blob" ~/.ssh/authorized_keys && exit 0
        printf "\n%s\n" "$key" >> ~/.ssh/authorized_keys || exit 1
        command -v restorecon >/dev/null 2>&1 && restorecon -RF ~/.ssh
        exit 0
    '
    # Аргументы — порты sshd, первый — новый. Пароль выключается сразу: скрипт
    # запускается только по ключу, значит ключ уже проверен.
    local sshd_setup='
        set -e
        S=; [ "$(id -u)" = 0 ] || S=sudo
        conf=/etc/ssh/sshd_config.d/00-sshi.conf
        { for p; do echo "Port $p"; done
          echo "PasswordAuthentication no"
          echo "KbdInteractiveAuthentication no"; } | $S tee "$conf" >/dev/null
        $S sshd -t
        eff=$($S sshd -T)
        echo "$eff" | grep -qx "passwordauthentication no" ||
            { echo "sshd не читает $conf: нет Include sshd_config.d или пароль включён раньше" >&2; exit 1; }
        want=$(printf "%s\n" "$@" | sort -n | tr "\n" " ")
        have=$(echo "$eff" | sed -n "s/^port //p" | sort -n | tr "\n" " ")
        [ "$want" = "$have" ] ||
            { echo "sshd слушает [$have] вместо [$want]: Port задан где-то ещё в /etc/ssh" >&2; exit 1; }
        if command -v semanage >/dev/null 2>&1; then
            $S semanage port -a -t ssh_port_t -p tcp "$1" 2>/dev/null || $S semanage port -m -t ssh_port_t -p tcp "$1"
        fi
        if command -v ufw >/dev/null 2>&1 && $S ufw status | grep -q "Status: active"; then
            $S ufw allow "$1/tcp" >/dev/null
        fi
        if command -v firewall-cmd >/dev/null 2>&1 && $S firewall-cmd --state >/dev/null 2>&1; then
            $S firewall-cmd -q --permanent --add-port="$1/tcp" && $S firewall-cmd -q --reload
        fi
        command -v systemctl >/dev/null 2>&1 || { echo "нет systemd, перезапусти sshd сам" >&2; exit 1; }
        $S systemctl daemon-reload
        # Ubuntu 22.10+: порты слушает ssh.socket, его генератор читает Port из sshd_config.
        if systemctl is-active -q ssh.socket; then $S systemctl restart ssh.socket; fi
        $S systemctl reload-or-restart ssh 2>/dev/null || $S systemctl reload-or-restart sshd
    '

    echo ":: 1/3 вход по паролю, ставлю ключ $fp"
    ssh "${opts[@]}" -T -o PreferredAuthentications=keyboard-interactive,password -o NumberOfPasswordPrompts=1 \
        -- "$user@$ip" "exec sh -c ${(qq)install_key}" < "$key" ||
        { echo 'sshi: не удалось установить ключ' >&2; return 1; }

    echo ":: 2/3 вход по ключу: пароль выключаю, sshd слушает 22 и $port"
    ssh "${opts[@]}" "${by_key[@]}" -t -- "$user@$ip" "exec sh -c ${(qq)sshd_setup} sh $port 22" ||
        { echo 'sshi: не удалось настроить sshd, Host не записан' >&2; return 1; }

    echo ":: 3/3 вход по ключу на $port: закрываю 22"
    if ! ssh "${opts[@]}" "${by_key[@]}" -t -p "$port" -o StrictHostKeyChecking=accept-new \
        -- "$user@$ip" "exec sh -c ${(qq)sshd_setup} sh $port"; then
        echo "sshi: порт $port недоступен или не настроен, 22 оставлен открытым" >&2
        port=22
    fi

    _ssh_write_host
}

# ssh (a)dd — записать в config уже настроенный сервер, ничего на нём не меняя:
#?   ssha user@ip <name> [-a] [-p порт=2222] — флаги в любом месте
#?   Ключ выбирается в fzf, с -a — сам: ssh по очереди предлагает ключи агента
#?   (не больше MaxAuthTries сервера, обычно 6). Одно подключение, отпечаток
#?   принятого ключа берётся из -v.
ssha() {
    emulate -L zsh
    local user ip name fp port
    local -a opts p auto keys
    zparseopts -D -E -F -- p:=p a=auto || return 1
    port=${p[-1]:-2222}
    if (( $# != 2 )) || [[ $port != <1-65535> ]]; then
        echo 'usage: ssha user@ip <name> [-a] [-p порт=2222]' >&2
        return 1
    fi
    _ssh_new_host "$@" || return 1
    if (( $#auto )); then
        for fp in ${(f)"$(ssh-add -l -E sha256 | grep -v -- '-CERT)$' | cut -d' ' -f2)"}; do
            keys+=(-i "$SSH_KEYS_DIR/${fp//\//_}.pub")
        done
    else
        _ssh_pick_key || return 1
        keys=(-i "$SSH_KEYS_DIR/${fp//\//_}.pub")
    fi
    echo ":: проверяю вход на $ip:$port"
    fp=$(setopt pipefail
        ssh "${opts[@]}" -v -T -p "$port" -o PreferredAuthentications=publickey -o IdentitiesOnly=yes \
            "${keys[@]}" -- "$user@$ip" true 2>&1 >/dev/null |
            sed -n 's/.*Server accepts key: .* \(SHA256:[^ ]*\).*/\1/p' | tail -n 1) && [[ -n $fp ]] ||
        { echo 'ssha: сервер не пустил по ключу, Host не записан' >&2; return 1; }
    echo ":: ключ $fp"
    _ssh_write_host
}
