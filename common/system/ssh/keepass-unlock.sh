# Разблокирует KeePassXC (SearchItems ждёт, пока введут пароль в его окне) и выгружает
# публичные части ключей агента в tmpfs: IdentityFile в ~/.ssh/config ссылается на них по отпечатку.
service=org.keepassxc.KeePassXC.MainWindow
object=/org/freedesktop/secrets
keys_dir=/run/user/$UID/ssh-keys

if ! busctl --user --timeout=infinity --quiet call "$service" "$object" \
  org.freedesktop.Secret.Service SearchItems 'a{ss}' 1 application sshc ||
  [[ $(busctl --user get-property "$service" "$object/aliases/default" org.freedesktop.Secret.Collection Locked) != 'b false' ]]; then
  echo 'ssh: KeePassXC не разблокирован' >&2
  exit 1
fi

identities=$(ssh-add -L) || {
  echo 'ssh: нет ключей в ssh-agent; проверь SSH_AUTH_SOCK и записи KeePassXC' >&2
  exit 1
}
[[ -d $keys_dir ]] || mkdir -m 700 "$keys_dir"
while IFS= read -r identity; do
  [[ ${identity%% *} == *-cert-v01@openssh.com ]] && continue
  fp=$(ssh-keygen -l -E sha256 -f /dev/stdin <<<"$identity")
  read -r _ fp _ <<<"$fp"
  printf '%s\n' "$identity" >"$keys_dir/${fp//\//_}.pub"
done <<<"$identities"
