# shellcheck shell=bash
# Сборка точек входа для терминала, меню и D-Bus.
mkdir -p "${out:?}/share/"{applications,dbus-1/services}
shopt -s nullglob
entries=("$SHARE"/applications/*.desktop)

desktop_id() {
  local valid='^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*){2,}$'
  local id
  if (( $# == 1 )); then
    id=$(basename "$1" .desktop)
    [[ $id =~ $valid ]] || id=$(sed -n 's/^StartupWMClass=//p' "$1")
    if [[ $id =~ $valid ]]; then
      echo "$id"
      return
    fi
  fi
  echo "nix.bwrapper.app_${PACKAGE_NAME//[^A-Za-z0-9_]/_}"
}

# Режим pasta задаёт argv[0] из systemd. Для sing-box важен /proc/<pid>/exe,
# поэтому реальный файл в обеих сборках носит имя приложения.
pasta="$out/libexec/pasta/$MAIN"
install -Dm555 "$PASTA_BIN" "$pasta"
install -Dm555 "$PASTA_BIN.avx2" "$out/libexec/pasta/avx2/$MAIN"
ln -s "avx2/$MAIN" "$pasta.avx2"

id=${APP_ID:-$(desktop_id "${entries[@]}")}
cmd="$out/libexec/sandbox-command"
makeWrapper "$LAUNCH" "$cmd" --set SANDBOX_APP_ID "$id" --add-flag "$pasta" --add-flag "$COMMAND"
makeWrapper "$cmd" "$out/bin/$MAIN" --add-flag "$MAIN"

# Plasma разбирает %U и аргументы, вся команда Exec выполняется внутри bwrap.
for file in "${entries[@]}"; do
  sed -E -e "s|^\s*Exec\s*=|Exec=$cmd |" \
    -e "s|^\s*TryExec\s*=.*|TryExec=$cmd|" -e '/^\s*DBusActivatable\s*=/d' \
    "$file" > "$out/share/applications/${file##*/}"
done
for dir in "$SHARE"/{icons,pixmaps}; do
  [[ ! -d "$dir" ]] || ln -s "$dir" "$out/share/"
done
for file in "$SHARE"/dbus-1/services/*.service; do
  sed -E "s|^\s*Exec\s*=.*|Exec=$out/bin/$MAIN|" "$file" > "$out/share/dbus-1/services/${file##*/}"
done
