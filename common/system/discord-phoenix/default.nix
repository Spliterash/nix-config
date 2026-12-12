{ username, ... }:
{
  xdg.mime.defaultApplications."x-scheme-handler/discord" = [ "discord-phoenix.desktop" ];

  home-manager.users.${username}.imports = [ ./home.nix ];
}
