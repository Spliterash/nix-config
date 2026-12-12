{ pkgs, username, ... }:
{
  xdg.mime.defaultApplications."x-scheme-handler/discord" = [ "com.discord.libdiscord.desktop" ];

  nix.obtainium.connectors = [
    (pkgs.writers.writePython3Bin "nix-obtainium-discord" { } ./obtainium-connector.py)
  ];

  home-manager.users.${username}.imports = [ ./home.nix ];
}
