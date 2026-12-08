#!/usr/bin/env bash

# Украденно у Владека, показывает снапшоты которые есть для текущей папки и позволяет быстренько посмотреть
zcd() {
  local dataset fsroot target mountroot

  # Verify it is actually a ZFS dataset
  if [[ $(findmnt -n -o FSTYPE -T "$PWD") != zfs ]]; then
    echo "Error: '$PWD' is not on a ZFS dataset."
    return 1
  fi

  # 1. Get the dataset name
  # FSROOT — путь внутри датасета: у bind-маунтов impermanence он не /, а TARGET — куда смонтировано
  dataset=$(findmnt -n -v -o SOURCE -T "$PWD")
  fsroot=$(findmnt -n -o FSROOT -T "$PWD")
  target=$(findmnt -n -o TARGET -T "$PWD")

  # 2. Check its mountpoint via zfs get
  mountroot=$(zfs get -H -o value mountpoint "$dataset") || return 1

  # Handle cases where ZFS delegates mounting (e.g., fstab)
  if [[ "$mountroot" == "legacy" || "$mountroot" == "none" ]]; then
    mountroot=$(findmnt -n -r -o TARGET,FSROOT -S "$dataset" | awk '$2 == "/" { print $1; exit }')
  fi

  local snap_dir="${mountroot%/}/.zfs/snapshot"

  if [ ! -d "$snap_dir" ]; then
    echo "Error: No ZFS snapshots found for this dataset at $snap_dir."
    return 1
  fi

  # Calculate the path relative to the mountpoint
  local rel_path="${fsroot%/}${PWD#"$target"}"

  # Select snapshot using fzf
  local selected_snap=$(\command ls -1 "$snap_dir" | fzf --prompt="Select ZFS Snapshot: ")

  if [ -z "$selected_snap" ]; then
    return 0
  fi

  local target_dir="$snap_dir/$selected_snap$rel_path"

  if [ -d "$target_dir" ]; then
    cd "$target_dir" || return 1
    echo "Moved to snapshot: $selected_snap"
  else
    echo "Error: This directory does not exist in the selected snapshot."
    return 1
  fi
}

# навайбленная фигня чтобы смотреть чё слетит при ребуте
dirty() {
  sudo -v || return 1
  local home_dir="${HOME%/}"
  local list
  list=$(
    sudo zfs diff -F zroot/root@blank 2>/dev/null \
      | awk -F'\t' -v home="$home_dir" '
          function under(path, prefix) {
            return path == prefix || index(path, prefix "/") == 1
          }

          NR==FNR {
            mountpoint = $0
            if (mountpoint == "" || mountpoint == "/" || mountpoint == home) next
            if (mountpoint == "/tmp" || under(mountpoint, home)) {
              skip[mountpoint] = 1
            }
            next
          }

          {
            path = $NF
            if (path == home) next
            if (!under(path, home)) next
            for (mountpoint in skip) {
              if (under(path, mountpoint)) next
            }

            ch  = $1
            col = (ch == "+") ? "32" : (ch == "-") ? "31" : (ch == "M") ? "33" : "35"
            printf "\033[%sm%s\033[0m\t%s\t%s\n", col, ch, $2, path
          }
        ' <(
          printf '/tmp\n'
          findmnt -rn -o TARGET 2>/dev/null
          sudo zfs list -H -o mountpoint -r zroot 2>/dev/null
        ) -
  )

  if [ -z "$list" ]; then
    echo "✔ грязный слой пуст — в $home_dir нет изменений поверх @blank"
    return 0
  fi

  # Неинтерактивный режим: просто список (для пайпов или `dirty -l`).
  if [ "$1" = "-l" ] || [ "$1" = "--list" ] || [ ! -t 1 ]; then
    printf '%s\n' "$list"
    return 0
  fi

  local selected selected_path
  selected=$(
    printf '%s\n' "$list" | fzf \
    --ansi \
    --delimiter='\t' \
    --nth=3 \
    --prompt='dirty> ' \
    --header='zroot/root@blank · enter=cd · q=выход' \
    --preview-window='right,55%,wrap' \
    --preview='
      p={3}
      if sudo test -d "$p"; then
        sudo ls -la --color=always "$p" 2>/dev/null | head -n 300
      elif sudo test -f "$p"; then
        if command -v bat >/dev/null 2>&1; then
          sudo bat --color=always --style=numbers --line-range=:300 "$p" 2>/dev/null
        else
          sudo sed -n "1,300p" "$p" 2>/dev/null
        fi
      elif sudo test -e "$p"; then
        sudo stat "$p" 2>/dev/null
      else
        echo "удалён в живом / (показываю из @blank):"
        sudo sed -n "1,300p" "/.zfs/snapshot/blank/${p#/}" 2>/dev/null || echo "(нет и в снапшоте)"
      fi
    ' \
    --bind='q:abort'
  ) || return 0

  selected_path=$(printf '%s\n' "$selected" | awk -F'\t' '{print $3}')
  [ -n "$selected_path" ] || return 0

  if ! sudo test -d "$selected_path"; then
    selected_path=${selected_path%/*}
  fi

  [ -n "$selected_path" ] || selected_path=/
  cd "$selected_path" || return 1
}

# Быстрый apply только Home Manager из NixOS-конфига.
# hms [flake_path=~/config] [nixos_config=$HOST] [hm_user=$USER]
hms() {
  local flake="${1:-$HOME/config}"
  local nixos_config="${2:-$HOST}"
  local hm_user="${3:-$USER}"
  local attr="nixosConfigurations.${nixos_config}.config.home-manager.users.${hm_user}.home.activationPackage"
  local generation

  echo "Building Home Manager generation: ${flake}#${attr}"
  if ! generation=$(nix build --no-link --print-out-paths "${flake}#${attr}"); then
    command -v notify-send >/dev/null 2>&1 && notify-send "Home Manager build failed"
    return 1
  fi

  echo "Activating: ${generation}"
  if ! "$generation/activate"; then
    command -v notify-send >/dev/null 2>&1 && notify-send "Home Manager activation failed"
    return 1
  fi

  command -v notify-send >/dev/null 2>&1 && notify-send "Home Manager activation success"
  exec "$SHELL"
}
