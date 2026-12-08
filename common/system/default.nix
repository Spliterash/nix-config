{ pkgs, flakePath, ... }:
{
  imports = [
    ./cli.nix
    ./impermanence.nix
    ./boot-generations.nix
    ./locale.nix
    ./users.nix
    ./ssh
    ./desktop
    ./gaming
    ./vpn.nix
    ./podman.nix
    ./gpu-screen-recorder.nix
    ./sync-backup.nix
    ./build-vm.nix
  ];

  # Use the default kernel rather than Zen, which can outpace ZFS support.
  boot.kernelPackages = pkgs.linuxPackages;

  # Enable networking
  networking.networkmanager.enable = true;

  services.zfs.autoScrub.enable = true;
  services.zfs.autoSnapshot.enable = true; # ! да, я включил снапшоты, саси (они бесплатные)

  # Windows dualboot хранит в RTC локальное время, а не UTC
  time.hardwareClockInLocalTime = true;

  programs.nh.enable = true;
  programs.nh.flake = flakePath;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;
  documentation.doc.enable = false;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    inxi
    libnotify # notify-send
    ayugram-desktop
    nixd
    sshfs
    libva-utils
    nixfmt
    unrar
    #  vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    #  wget
  ];

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  # Open ports in the firewall.
  # Syncthing из home-manager порты не открывает: 22000 — синхронизация, 21027/udp — поиск в LAN.
  networking.firewall.allowedTCPPorts = [ 22000 ];
  networking.firewall.allowedUDPPorts = [
    22000
    21027
  ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;
}
