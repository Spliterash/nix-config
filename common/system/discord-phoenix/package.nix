{
  lib,
  callPackage,
  nixcord,
  sunbird,
  buildFHSEnv,
  fetchurl,
  sunbirdHome,
}:
let
  appId = "com.discord.libdiscord";
  distro = (lib.importJSON "${sunbird}/discord.json").distros.linux-x86_64;
  # Nixcord ради иконок скачивает ещё один дистрибутив Phoenix для ARM64.
  icon = fetchurl {
    name = "discord-phoenix.png";
    url = "https://cdn.prod.website-files.com/6257adef93867e50d84d30e2/62fddf0fde45a8baedcc7ee5_847541504914fd33810e70a0ea73177e%20(2)-1.png";
    hash = "sha256-EYSLXxyKfylMYhHC8NDcg6iii/4e8IKajaz99HXF5aI=";
  };
in
callPackage "${nixcord}/pkgs/discord/phoenix" {
  sunbird = sunbird // {
    phoenixSource = {
      inherit (distro) version url;
      hash = "sha256:${distro.sha256}";
    };
    meta.platforms = [ "x86_64-linux" ];
  };
  useFHSEnv = true;
  buildFHSEnv =
    attrs:
    buildFHSEnv (
      final:
      let
        prev = attrs final;
      in
      prev
      // {
        profile = (prev.profile or "") + ''
          export PHOENIX_HOME=${lib.escapeShellArg sunbirdHome}
        '';
        # В песочнице нет доступа к KeePassXC.
        runScript = "${prev.runScript} --secrets file";
        extraInstallCommands = ''
          mkdir -p "$out/share/icons/hicolor/32x32/apps"
          ln -s "${prev.passthru.desktopItem}/share/applications" "$out/share/applications"
          install -m444 "${icon}" "$out/share/icons/hicolor/32x32/apps/${appId}.png"
        '';
        passthru = prev.passthru // {
          inherit appId;
          sandboxProfile = "discord";
          unwrapped = prev.passthru.payload;
        };
      }
    );
}
