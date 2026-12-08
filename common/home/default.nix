{ ... }:
{
  xdg.enable = true;
  xdg.autostart.enable = true;

  imports = [
    # Методы
    ./mutable-json.nix

    # База
    ./cli.nix
    ./plasma
    ./sound
    ./syncthing.nix
    ./ssh.nix
    ./gpg.nix

    # Свалка
    ./soft/packages.nix
    ./soft/jetbrains/idea.nix
    ./soft/vscode
    ./soft/wezterm
    ./soft/furryfox
    ./soft/sourcegit
    ./soft/keepassxc.nix
    ./soft/vesktop.nix
    ./soft/freesm.nix
    ./soft/donut.nix
    ./soft/media.nix
  ];
}
