{
  lib,
  pkgs,
  config,
  inputs,
  ...
}:
let
  sunbirdDir = "discord-phoenix/sunbird-nix";
  # Внутри песочницы local профиля смонтирован как ~/.local.
  sunbirdHostDir = ".bwrapper/${package.sandboxProfile}/local/share/${sunbirdDir}";
  package = pkgs.callPackage ./package.nix {
    inherit (inputs) nixcord;
    inherit sunbird;
    sunbirdHome = "${config.xdg.dataHome}/${sunbirdDir}";
  };
  phoenix = pkgs.sandbox.app {
    app.package = package;
    # ksni регистрирует org.kde.StatusNotifierItem-<PID>-<номер>.
    # В PID namespace bwrap процесс клиента после exec имеет PID 2.
    dbus.session.owns = [ "org.kde.StatusNotifierItem-2-1" ];
  };
  desktopFile = "${package.appId}.desktop";
  openDiscordLink = pkgs.writeShellScript "discord-phoenix-open-link" ''
    url=$1
    exec ${lib.getExe phoenix} "discord://''${url#https://}"
  '';

  #? https://github.com/sunbird-tools/plugins
  #? https://github.com/sunbird-tools/sunbird/tree/main/plugins
  plugins = {
    #! Ctrl+Up to reply
    fakenitro = true;
    message-logger = true;
    no-f1 = true;
    platform-indicators = false;
    reverse-image-search = true;
    silent-typing = true;
    favorite-anything = true;
    clear-urls = true;
    no-telemetry = true;
    bigger-stream-preview = true;
    no-ads = true;
    gif-paste = true;
  };
  enabled = lib.attrNames (lib.filterAttrs (_: lib.id) plugins);
  disabled = lib.attrNames (lib.filterAttrs (_: enabled: !enabled) plugins);
  # Из каталога внешних плагинов скачиваются только включённые.
  externalPlugins = lib.listToAttrs (
    map (
      plugin:
      lib.nameValuePair plugin.name (
        pkgs.fetchurl {
          inherit (plugin) url;
          hash = "sha256:${plugin.sha256}";
        }
      )
    ) (lib.importJSON pkgs.obtainium.sunbird-plugins.src)
  );
  bundled = lib.filter (name: !builtins.hasAttr name externalPlugins) enabled;
  sunbird = pkgs.runCommand "sunbird-${pkgs.obtainium.sunbird.version}" { } ''
    mkdir -p "$out/lib"
    tar --extract --gzip --file ${pkgs.obtainium.sunbird.src} --directory "$out" \
      discord.json plugins/libphoenix-linux-x86_64.so ${
        lib.escapeShellArgs (map (name: "plugins/${name}.wasm") bundled)
      }
    mv "$out/plugins/libphoenix-linux-x86_64.so" "$out/lib/libphoenix.so"
  '';
  choices = pkgs.writeText "sunbird-settings.json" (
    builtins.toJSON {
      inherit enabled disabled;
      settings = {
        platform-indicators = {
          memberList = true;
          messageHeaders = true;
          profileBadges = true;
        };
        silent-typing = {
          enabled = true;
          show_button = false;
        };
      };
    }
  );
  autostartItem = pkgs.makeDesktopItem {
    name = package.appId;
    desktopName = "Discord Phoenix";
    exec = "${lib.getExe phoenix} --start-minimized";
  };
in
{
  # Пользовательский обработчик discord:// имеет приоритет над системным.
  programs.plasma.configFile."mimeapps.list"."Default Applications"."x-scheme-handler/discord" =
    desktopFile;

  xdg = {
    # Локальный ярлык Sunbird имеет приоритет над пакетом в профиле.
    dataFile."applications/${desktopFile}".source = "${phoenix}/share/applications/${desktopFile}";
    autostart.entries = [ "${autostartItem}/share/applications/${desktopFile}" ];

    configFile."handlr/handlr.toml".text = /* toml */ ''
      [[handlers]]
      exec = "${openDiscordLink} %u"
      regexes = ['^https://(www\.)?discord\.com/.*']
    '';
  };

  home = {
    packages = [ phoenix ];

    file = lib.genAttrs' enabled (
      name:
      lib.nameValuePair "${sunbirdHostDir}/plugins/${name}.wasm" {
        source = externalPlugins.${name} or "${sunbird}/plugins/${name}.wasm";
      }
    );

    # sunbird rewrites plugins.json
    activation.sunbirdSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] /* bash */ ''
      sunbird_merge_settings() (
        home=${lib.escapeShellArg "${config.home.homeDirectory}/${sunbirdHostDir}"}
        export PATH=${
          lib.makeBinPath [
            pkgs.coreutils
            pkgs.jq
          ]
        }
        run mkdir --parents "$home"
        if [ -f "$home/plugins.json" ]; then
          current="$home/plugins.json"
        else
          current=${pkgs.writeText "sunbird-empty.json" "{}"}
        fi

        merged=$(jq --slurp '
          .[0] as $current | .[1] as $managed |
          $current * {
            enabled: (($current.enabled // []) - $managed.disabled + $managed.enabled | unique),
            disabled: (($current.disabled // []) - $managed.enabled + $managed.disabled | unique),
            settings: (($current.settings // {}) * $managed.settings)
          }
        ' "$current" ${choices})

        if [ -z "''${DRY_RUN:-}" ]; then
          tmp=$(mktemp "$home/.plugins.XXXXXXXX")
          trap 'rm --force "$tmp"' EXIT
          printf '%s\n' "$merged" > "$tmp"
          mv --force --no-target-directory "$tmp" "$home/plugins.json"
        fi
      )
      sunbird_merge_settings
    '';
  };
}
