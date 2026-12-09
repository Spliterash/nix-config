{ username, ... }:
{
  imports = [ ./backup.nix ];

  home-manager.users.${username}.services.syncthing.enable = true;

  # Syncthing из home-manager порты не открывает: 22000 — синхронизация, 21027/udp — поиск в LAN.
  networking.firewall.allowedTCPPorts = [ 22000 ];
  networking.firewall.allowedUDPPorts = [
    22000
    21027
  ];
}
