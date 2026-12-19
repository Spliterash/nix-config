{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  # Виртуальный адрес для --dns-forward. Реальный DNS хоста может быть
  # на его loopback или в закрытой для приложения локальной сети.
  dnsForward = "169.254.1.53";
  nmOnline = lib.getExe' config.networking.networkmanager.package "nm-online";
  netns = pkgs.writeShellScript "sandbox-net" ''
    set -eu
    ${pkgs.nftables}/bin/nft --define dns=${dnsForward} -f ${./nft-rules}
    exec ${pkgs.systemd}/bin/systemd-notify --ready --exec ';' ${pkgs.coreutils}/bin/sleep infinity
  '';

  mkSandbox =
    pkgs:
    let
      # Вариант AVX2 уже оптимизирован. Без этой проверки он повторно ищет
      # <имя>.avx2, если исполняемый файл назван как приложение.
      passt = pkgs.passt.overrideAttrs (old: {
        postPatch = old.postPatch + ''
          substituteInPlace arch.c \
            --replace-fail '#ifdef __x86_64__' '#if defined(__x86_64__) && !defined(__AVX2__)'
        '';
      });

      launch = pkgs.writeShellApplication {
        name = "sandbox-launch";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.systemd
          pkgs.util-linux
        ];
        text = ''
          id=$SANDBOX_APP_ID
          net="sandbox-net@$id.service"
          runtime="$XDG_RUNTIME_DIR/sandbox-$id"
          systemctl --user start "$net"

          # Запущенный держатель сети переживает switch. Обе ссылки готовим
          # атомарно, используя его текущий PID и пакет из нового поколения.
          pid=$(systemctl --user show --property=MainPID --value "$net")
          mkdir -p "$runtime"
          chmod 700 "$runtime"
          ln -s "/proc/$pid/ns" "$runtime/.ns.$$" && mv -Tf "$runtime/.ns.$$" "$runtime/ns"
          ln -s "$1" "$runtime/.pasta.$$" && mv -Tf "$runtime/.pasta.$$" "$runtime/pasta"
          shift
          systemctl --user start "sandbox-pasta@$id.service"

          # nix-bwrapper наследует cwd, а исходный каталог может быть скрыт.
          cd "$HOME"
          exec systemd-run --user --scope --quiet --slice=app.slice --unit="app-flatpak-$id-$$" \
            nsenter --user="$runtime/ns/user" --net="$runtime/ns/net" --preserve-credentials -- "$@"
        '';
      };

      # Подгоняем пресет desktop из nix-bwrapper под нашу модель изоляции:
      # 1. Каталоги профиля монтируем по их реальному пути хоста, а на ~/.config,
      #    ~/.local и ~/.cache ставим симлинки — так xdg-desktop-portal (OpenFile /
      #    OpenDirectory) видит совпадающий с хостом путь через /proc/self/fd/N.
      # 2. Убираем лишний org.freedesktop.portal.Flatpak (flatpak-spawn), фиктивные
      #    имена интерфейсов из session talks и сессионные имена из system talks.
      desktopPreset =
        { config, lib, ... }@args:
        let
          desktop = pkgs.bwrapperPresets.desktop args;
          sandboxDirs = desktop.config.mounts.sandbox;
          hostPath = e: "$HOME/.bwrapper/${config.app.bwrapPath}/${e.name}";
          droppedSessionTalks = [
            "org.freedesktop.portal.Flatpak"
            "org.freedesktop.portal.Notifications"
            "org.freedesktop.portal.FileChooser"
          ];
        in
        desktop
        // {
          config = lib.mkMerge [
            (
              desktop.config
              // {
                dbus = desktop.config.dbus // {
                  session = desktop.config.dbus.session // {
                    talks = lib.subtractLists droppedSessionTalks desktop.config.dbus.session.talks;
                  };
                  system = desktop.config.dbus.system // {
                    talks = [ ];
                  };
                };
                mounts = desktop.config.mounts // {
                  sandbox = map (e: {
                    inherit (e) name;
                    path = hostPath e;
                  }) sandboxDirs;
                };
              }
            )
            {
              fhsenv.bwrap.additionalArgs = lib.mkBefore (
                map (e: ''--symlink "${hostPath e}" "${e.path}"'') sandboxDirs
              );
            }
          ];
        };

      # nix-bwrapper пересоздаёт сокеты D-Bus и .flatpak-info на каждом старте.
      # Держим блокировку до монтирования этих файлов внутри bwrap.
      flock = lib.getExe' pkgs.util-linux "flock";
      preset =
        { config, ... }:
        let
          shared =
            lib.optional (!config.fhsenv.opts.unshareNet) "network"
            ++ lib.optional (!config.fhsenv.opts.unshareIpc) "ipc";
          sockets =
            lib.optional config.sockets.wayland "wayland"
            ++ lib.optional config.sockets.x11 "x11"
            ++ lib.optional config.sockets.pulseaudio "pulseaudio"
            ++ lib.optional config.sockets.cups "cups";
          filesystems = lib.optional config.sockets.pipewire "xdg-run/pipewire-0";
          contextLines =
            lib.optional (shared != [ ]) "shared=${lib.concatStringsSep ";" shared};"
            ++ lib.optional (sockets != [ ]) "sockets=${lib.concatStringsSep ";" sockets};"
            ++ lib.optional (filesystems != [ ]) "filesystems=${lib.concatStringsSep ";" filesystems};";
          runtimeDir = "$XDG_RUNTIME_DIR/sandbox-$SANDBOX_APP_ID";
          # nix-bwrapper пробрасывает все $XDG_RUNTIME_DIR/wayland-* (включая .lock
          # и сокеты других композиторов), а при sockets.x11=true вызывает
          # xwayland-satellite в stage2, когда wayland_binds ещё пуст.
          waylandBindCmd = ''
            wayland_binds=()
            if [[ -n ''${WAYLAND_DISPLAY:-} ]]; then
              wayland_socket=$WAYLAND_DISPLAY
              [[ $wayland_socket == /* ]] || wayland_socket="$XDG_RUNTIME_DIR/$wayland_socket"
              [[ ! -S $wayland_socket ]] || wayland_binds=(--ro-bind "$wayland_socket" "$wayland_socket")
            fi
          '';
        in
        {
          imports = [ desktopPreset ];
          script.preCmds = {
            stage1 = lib.mkMerge [
              (lib.mkBefore ''
                exec 9>"${runtimeDir}/launch.lock" || exit 1
                ${flock} 9 || exit 1
              '')
              (lib.mkIf (!config.mounts.privateTmp) ''
                mkdir -p "${runtimeDir}/tmp" && chmod 700 "${runtimeDir}/tmp" || exit 1
              '')
              # nix-bwrapper пишет фейковый instance-id = 0 (child-pid: 1) и не заполняет
              # [Context]. Задаём уникальный instance-id на экземпляр, пишем [Context],
              # а реальный bwrapinfo.json заполнит сам bwrap через --info-fd.
              (lib.mkIf config.flatpak.enable (
                lib.mkAfter ''
                  sandbox_instance="$$"
                  mkdir -p "$XDG_RUNTIME_DIR/.flatpak/$sandbox_instance" && chmod 700 "$XDG_RUNTIME_DIR/.flatpak/$sandbox_instance" || exit 1
                  trap 'rm -rf "$XDG_RUNTIME_DIR/.flatpak/$sandbox_instance"; trap - SIGTERM && kill $(jobs -p) 2>/dev/null' SIGINT SIGTERM EXIT
                  printf '%s\n' \
                    "[Application]" \
                    "name=${config.app.id}" \
                    "" \
                    "[Instance]" \
                    "instance-id = $sandbox_instance" \
                    "system-bus-proxy = true" \
                    "session-bus-proxy = true" \
                    ${
                      lib.optionalString (contextLines != [ ]) ''"" "[Context]" ${lib.escapeShellArgs contextLines}''
                    } \
                    > "$HOME/.bwrapper/${config.app.bwrapPath}/.flatpak-info" || exit 1
                ''
              ))
            ];
            stage2 = lib.mkIf config.sockets.x11 (lib.mkBefore waylandBindCmd);
            stage4 = lib.mkMerge [
              (lib.mkIf config.flatpak.enable ''
                exec {bwrap_info_fd}>"$XDG_RUNTIME_DIR/.flatpak/$sandbox_instance/bwrapinfo.json" || exit 1
              '')
              (lib.mkIf config.sockets.wayland waylandBindCmd)
              # nix-bwrapper пробрасывает все $XDG_RUNTIME_DIR/pipewire-*, включая
              # привилегированный pipewire-0-manager и .lock. Оставляем только pipewire-0.
              (lib.mkIf config.sockets.pipewire ''
                pipewire_binds=()
                [[ ! -S "$XDG_RUNTIME_DIR/pipewire-0" ]] || pipewire_binds=(--ro-bind "$XDG_RUNTIME_DIR/pipewire-0" "$XDG_RUNTIME_DIR/pipewire-0")
              '')
            ];
          };
          app.addPkgs = [ (pkgs.writeTextDir "etc/resolv.conf" "nameserver ${dnsForward}\n") ];
          dbus.session.owns = [
            config.app.id
            "${config.app.id}.*"
          ];
          sockets.x11 = lib.mkOverride 900 false; # сильнее mkDefault пресета, слабее настроек приложения
          mounts = {
            # Вместо общего /tmp/app/<id> держим /tmp приложения внутри $XDG_RUNTIME_DIR (0700).
            privateTmp = lib.mkDefault false;
            read = [
              "$HOME/.config/kdeglobals"
              "$HOME/.config/kdedefaults"
            ];
          };
          fhsenv = {
            performDesktopPostInstall = false;
            # Вложенные userns нужны только Electron/Chromium-приложениям (включать явно).
            opts.allowNestedUserNamespaces = lib.mkOverride 900 false;
            bwrap.additionalArgs = [
              "--dev /dev"
              "--dev-bind-try /dev/dri /dev/dri"
            ]
            ++ lib.optional (!config.mounts.privateTmp) ''--bind "${runtimeDir}/tmp" /tmp''
            ++ lib.optional config.flatpak.enable ''--info-fd "$bwrap_info_fd"'';
          };
        };

      # У buildFHSEnv точкой входа служит runScript. Делаем его доступным
      # по имени из Exec, убирая свой каталог из PATH во избежание рекурсии.
      fhsCommand =
        package:
        pkgs.writeShellScriptBin package.meta.mainProgram ''
          export PATH="''${PATH#"''${0%/*}:"}"
          exec ${package.args.runScript or "bash"} "$@"
        '';

      # ID из .desktop становится известен только при сборке пакета.
      autoId = "$SANDBOX_APP_ID";
      app =
        arg:
        let
          mod = if lib.isDerivation arg then { app.package = arg; } else arg;
          inherit (mod.app) package;
          main = package.meta.mainProgram;
          isFhs = package ? fhsenv && package ? args;
          cfg =
            (pkgs.bwrapperEval {
              imports = [
                preset
                mod
              ];
              app = {
                id = lib.mkDefault autoId;
                bwrapPath = lib.mkDefault (package.sandboxProfile or (lib.toLower main));
              }
              // lib.optionalAttrs isFhs {
                isFhsenv = true;
                package = lib.mkForce null;
                package-unwrapped = package.unwrapped or package;
              };
            }).config;
          args =
            if isFhs then
              package.args
            else
              {
                name = lib.getName package;
                targetPkgs = _: [ ]; # nix-bwrapper уже добавляет app.package
              };
          wrapped = cfg.build.fhsenv (
            args
            // {
              runScript = ''
                ${flock} --unlock 9 || exit 1
                exec 9>&-
                ${lib.optionalString isFhs "export PATH=${fhsCommand package}/bin:$PATH"}
                exec'';
            }
          );
        in
        pkgs.runCommand "${lib.getName package}-sandboxed" {
          meta.mainProgram = main;
          nativeBuildInputs = [ pkgs.makeWrapper ];
          MAIN = main;
          PACKAGE_NAME = lib.getName package;
          APP_ID = lib.optionalString (cfg.app.id != autoId) cfg.app.id;
          SHARE = "${if isFhs then wrapped else package}/share";
          COMMAND = lib.getExe' wrapped (wrapped.pname or wrapped.name);
          LAUNCH = lib.getExe launch;
          PASTA_BIN = lib.getExe' passt "pasta";
        } (builtins.readFile ./sandbox-launch.sh);

      tools = pkgs.writeShellApplication {
        name = "sandbox-probe";
        runtimeInputs = with pkgs; [
          coreutils
          gnugrep
          curl
          socat
          iproute2
          systemd
          util-linux
          wayland-utils
          (python3.withPackages (p: [ p.dbus-python ]))
        ];
        text = builtins.readFile ./probe.sh;
      };
    in
    {
      inherit app;
      probe =
        app {
          app = {
            package = tools;
            id = "nix.bwrapper.probe";
            bwrapPath = "probe";
          };
        }
        // {
          inherit tools;
        };
    };
in
{
  nixpkgs.overlays = [
    inputs.nix-bwrapper.overlays.default
    (final: _: { sandbox = mkSandbox final; })
  ];

  systemd.user.services = {
    "sandbox-net@" = {
      description = "Network namespace of sandboxed %i";
      serviceConfig = {
        Type = "notify";
        NotifyAccess = "all";
        RuntimeDirectory = "sandbox-%i";
        RuntimeDirectoryMode = "0700";
        ExecStart = "${pkgs.util-linux}/bin/unshare --user --map-current-user --net --keep-caps -- ${netns}";
      };
    };
    "sandbox-pasta@" = {
      description = "Internet for sandboxed %i";
      bindsTo = [ "sandbox-net@%i.service" ];
      after = [ "sandbox-net@%i.service" ];
      serviceConfig = {
        Type = "forking";
        PIDFile = "%t/sandbox-%i/pasta.pid";
        # pasta читает DNS один раз. В пользовательском systemd нет зависимости
        # от системного network-online.target, поэтому ждём сам NetworkManager.
        ExecStartPre = "${nmOnline} --quiet --wait-for-startup";
        ExecStart = lib.concatStringsSep " " [
          "%t/sandbox-%i/pasta --config-net --quiet --no-map-gw -4 -t none -u none -T none -U none"
          "--dns-forward ${dnsForward} --pid %t/sandbox-%i/pasta.pid"
          "--userns %t/sandbox-%i/ns/user --netns %t/sandbox-%i/ns/net"
        ];
        Restart = "always";
        RestartSec = "200ms";
      };
    };
  };
}
