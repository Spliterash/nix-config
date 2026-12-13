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
          # здесь, используя его текущий PID и пакет из нового поколения.
          pid=$(systemctl --user show --property=MainPID --value "$net")
          mkdir -p "$runtime"
          ln -sfnT "/proc/$pid/ns" "$runtime/ns"
          ln -sfnT "$1" "$runtime/pasta"
          shift
          systemctl --user start "sandbox-pasta@$id.service"

          # nix-bwrapper наследует cwd, а исходный каталог может быть скрыт.
          cd "$HOME"
          exec systemd-run --user --scope --quiet --slice=app.slice --unit="app-flatpak-$id-$$" \
            nsenter --user="$runtime/ns/user" --net="$runtime/ns/net" --preserve-credentials -- "$@"
        '';
      };

      # nix-bwrapper пересоздаёт сокеты D-Bus и .flatpak-info на каждом старте.
      # Держим блокировку до монтирования этих файлов внутри bwrap.
      flock = lib.getExe' pkgs.util-linux "flock";
      preset = { config, ... }: {
        imports = [ pkgs.bwrapperPresets.desktop ];
        script.preCmds.stage1 = lib.mkBefore ''
          exec 9>"$XDG_RUNTIME_DIR/sandbox-$SANDBOX_APP_ID/launch.lock" || exit 1
          ${flock} 9 || exit 1
        '';
        app.addPkgs = [ (pkgs.writeTextDir "etc/resolv.conf" "nameserver ${dnsForward}\n") ];
        dbus.session.owns = [
          config.app.id
          "${config.app.id}.*"
        ];
        sockets.x11 = lib.mkOverride 900 false; # сильнее mkDefault пресета, слабее настроек приложения
        mounts.read = [
          "$HOME/.config/kdeglobals"
          "$HOME/.config/kdedefaults"
        ];
        fhsenv = {
          performDesktopPostInstall = false;
          bwrap.additionalArgs = [
            "--dev /dev"
            "--dev-bind-try /dev/dri /dev/dri"
          ];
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
