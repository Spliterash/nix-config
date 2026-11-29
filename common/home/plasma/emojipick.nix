{ lib, pkgs, ... }:
let
  emojipick = pkgs.callPackage ../../packages/emojipick.nix { };
in
{
  home.packages = [ emojipick ];

  xdg.dataFile."applications/org.kde.plasma.emojier.desktop".text = ''
    [Desktop Entry]
    Hidden=true
  '';

  programs.plasma.shortcuts = {
    "services/org.kde.plasma.emojier.desktop"._launch = "none";
    emojipick.toggle = "Meta+.";
  };

  systemd.user.services = {
    emojipick = {
      Unit = {
        Description = "EmojiPick daemon";
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${lib.getExe emojipick} --daemon";
        Restart = "on-failure";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
    ydotoold = {
      Unit = {
        Description = "ydotool input daemon";
        PartOf = [ "graphical-session.target" ];
      };
      Service.ExecStart = "${lib.getExe' pkgs.ydotool "ydotoold"} --socket-path=%t/.ydotool_socket";
    };
  };
}
