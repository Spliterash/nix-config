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
    ./gpg.nix

    ./soft
  ];
}
