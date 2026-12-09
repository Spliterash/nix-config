{
  pkgs,
  lib,
  username,
  ...
}:
let
  keepassUnlock = pkgs.writeShellApplication {
    name = "keepass-unlock";
    runtimeInputs = with pkgs; [
      systemd
      openssh
    ];
    text = builtins.readFile ./keepass-unlock.sh;
  };
in
{
  # Enable the OpenSSH daemon.
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      AllowUsers = [ username ];
      AuthenticationMethods = "publickey";
      PubkeyAuthentication = true;
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  programs.ssh = {
    startAgent = true;
    # Без X11 enableAskPassword по умолчанию выключен, даже в Plasma Wayland.
    enableAskPassword = true;
    askPassword = "${pkgs.kdePackages.ksshaskpass}/bin/ksshaskpass";
    # Любой ssh (git, sshfs, IDE) при заблокированной базе открывает окно KeePassXC.
    extraConfig = ''
      Match localuser ${username} exec "${lib.getExe keepassUnlock}"
    '';
  };
  environment.systemPackages = [
    keepassUnlock
    pkgs.sshfs
  ];

  home-manager.users.${username} =
    { config, ... }:
    {
      home.file.".ssh/config".source =
        config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Sync/SSH/config";
      home.file.".ssh/known_hosts".source =
        config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Sync/SSH/known_hosts";
    };
}
