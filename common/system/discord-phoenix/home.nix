{
  lib,
  pkgs,
  config,
  ...
}:
let
  sunbirdDir = "discord-phoenix/sunbird-nix";
  sunbirdHome = "${config.xdg.dataHome}/${sunbirdDir}";
  #? релизный site.tar.gz: готовый загрузчик и все плагины, раст не собираем
  sunbird = pkgs.runCommand "sunbird-${pkgs.obtainium.sunbird.version}" { } ''
    mkdir $out
    tar --extract --gzip --file ${pkgs.obtainium.sunbird.src} --directory $out
  '';
  phoenix = pkgs.callPackage ./package.nix {
    sunbirdLoader = "${sunbird}/plugins/libphoenix-linux-x86_64.so";
    inherit sunbirdHome;
  };
  openDiscordLink = pkgs.writeShellScript "discord-phoenix-open-link" ''
    url=$1
    exec ${lib.getExe phoenix} "discord://''${url#https://}"
  '';

  #? https://github.com/sunbird-tools/plugins
  #? https://github.com/sunbird-tools/sunbird/tree/main/plugins
  plugins = {
    #! Ctrl+Up to reply
    fakenitro = true;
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
  autostartItem = pkgs.runCommand "discord-phoenix-autostart" { } ''
    mkdir $out
    sed '/^\[Desktop Entry\]/,/^\[/s|^Exec=.*|Exec=discord-phoenix --start-minimized|' \
      ${phoenix}/share/applications/discord-phoenix.desktop > $out/discord-phoenix.desktop
  '';
in
{
  home.packages = [ phoenix ];
  xdg.autostart.entries = [ "${autostartItem}/discord-phoenix.desktop" ];

  xdg.configFile."handlr/handlr.toml".text = /* toml */ ''
    [[handlers]]
    exec = "${openDiscordLink} %u"
    regexes = ['^https://(www\.)?discord\.com/.*']
  '';

  xdg.dataFile = lib.genAttrs' enabled (
    name:
    lib.nameValuePair "${sunbirdDir}/plugins/${name}.wasm" {
      source = "${sunbird}/plugins/${name}.wasm";
    }
  );

  # sunbird rewrites plugins.json
  home.activation.sunbirdSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] /* bash */ ''
    sunbird_merge_settings() (
      home=${lib.escapeShellArg sunbirdHome}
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
}
