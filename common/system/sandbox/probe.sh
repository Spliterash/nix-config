# С аргументами check.sh запускает этой же обёрткой команды в песочнице.
if (( $# )); then exec "$@"; fi

failed=0
fail() {
  echo "FAIL $1"
  failed=1
}

check() {
  local name=$1
  shift
  if "$@"; then
    echo "PASS $name"
  else
    fail "$name"
  fi
}

check_closed() {
  if timeout 3 socat -u - "$2" </dev/null 2>/dev/null; then
    fail "закрыт $1"
  else
    echo "PASS закрыт $1"
  fi
}

for path in "$HOME/.ssh" "$HOME/Sync" /persistent /shit "$XDG_RUNTIME_DIR/gnupg" "$XDG_RUNTIME_DIR/pipewire-0-manager" /dev/input /dev/uinput; do
  check "нет $path" test ! -e "$path"
done
if [[ -n ${SANDBOX_PROBE_HIDDEN:-} ]]; then
  read -ra hidden <<<"$SANDBOX_PROBE_HIDDEN"
  for path in "${hidden[@]}"; do
    check "нет $path" test ! -e "$path"
  done
fi
if [[ ${SANDBOX_PROBE_DRI:-} == 1 ]]; then
  check "есть /dev/dri" test -d /dev/dri
fi
if [[ -n ${SANDBOX_PROBE_UID:-} ]]; then
  check "uid $SANDBOX_PROBE_UID" test "$(id -u)" = "$SANDBOX_PROBE_UID"
fi
check "юнит app.slice/app-flatpak-*" grep -q 'app.slice/app-flatpak-' /proc/self/cgroup
check "есть /.flatpak-info" test -f /.flatpak-info
check "реальный instance-id в /.flatpak-info" grep -Eq '^instance-id = [1-9][0-9]*$' /.flatpak-info
check "[Context] в /.flatpak-info" grep -qx '\[Context\]' /.flatpak-info
check "shared=network; в /.flatpak-info" grep -qx 'shared=network;' /.flatpak-info
check "sockets=wayland;pulseaudio; в /.flatpak-info" grep -qx 'sockets=wayland;pulseaudio;' /.flatpak-info
check "filesystems=xdg-run/pipewire-0; в /.flatpak-info" grep -qx 'filesystems=xdg-run/pipewire-0;' /.flatpak-info
check "CapEff 0" grep -Eq '^CapEff:[[:space:]]*0+$' /proc/self/status
check "нет вложенного userns" bash -c '! unshare --user true 2>/dev/null'
mkdir -p "$HOME/.local/share"
check "запись ~/.local/share/probe-owner" touch "$HOME/.local/share/probe-owner"
exec 3<"$HOME/.local/share/probe-owner"
check "fd ~/.local указывает на путь хоста" test "$(readlink /proc/self/fd/3)" = "$HOME/.bwrapper/probe/local/share/probe-owner"
exec 3<&-
check "интернет 200" test "$(curl -sS -m10 -o /dev/null -w '%{http_code}' https://example.com)" = 200

port=${SANDBOX_PROBE_PORT:-80}
read -ra addresses <<<"${SANDBOX_PROBE_ADDRS:-}"
for address in "${addresses[@]}"; do
  check_closed "$address:$port" "TCP4:$address:$port"
done
check_closed "@sandbox-probe-host" ABSTRACT-CONNECT:sandbox-probe-host

if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
  if info=$(wayland-info); then
    for protocol in org_kde_kwin_fake_input zkde_screencast_unstable_v1 ext_data_control_manager_v1 org_kde_plasma_window_management; do
      if [[ $info == *"$protocol"* ]]; then
        fail "Wayland без $protocol"
      else
        echo "PASS Wayland без $protocol"
      fi
    done
  else
    fail "wayland-info"
  fi
fi
exit "$failed"
