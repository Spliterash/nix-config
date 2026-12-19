{
  pkgs,
  lib,
  username,
  ...
}:
{
  environment.systemPackages = [
    (pkgs.sandbox.app {
      app.package = pkgs.ayugram-desktop;
      mounts.readWrite = [ "$HOME/Downloads/AyuGram Desktop" ];
    })
  ];

  home-manager.users.${username} = {
    xdg.configFile."wireplumber/wireplumber.conf.d/10-ayugram-volume.conf".text = builtins.toJSON {
      "stream.rules" = [
        {
          matches = [ { "node.name" = "~.*[Aa]yu[Gg]ram.*"; } ];
          actions.update-props."application.id" = "com.ayugram.desktop";
        }
      ];
    };

    systemd.user.services.telegram-priority = {
      Unit = {
        Description = "Pause media while Telegram plays or records audio";
        PartOf = [ "pipewire.service" ];
        After = [ "pipewire.service" ];
      };
      Service = {
        ExecStart = lib.getExe (
          pkgs.writeShellApplication {
            name = "telegram-priority";
            runtimeInputs = with pkgs; [
              pipewire
              jq
              playerctl
            ];
            text = builtins.readFile ./telegram-priority.sh;
          }
        );
        Restart = "always";
        RestartSec = 2;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
