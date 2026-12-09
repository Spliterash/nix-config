{ pkgs, lib, username, ... }:
{
  xdg.mime.defaultApplications = lib.genAttrs [
    "audio/*"
    "video/*"
  ] (_: [ "mpv.desktop" ]);

  home-manager.users.${username}.programs.mpv = {
    enable = true;
    scripts = with pkgs.mpvScripts; [
      mpris
    ];
  };
}
