{ username, ... }:
{
  xdg.mime.defaultApplications."x-scheme-handler/discord" = [ "com.discord.libdiscord.desktop" ];

  home-manager.users.${username}.imports = [ ./home.nix ];
}
