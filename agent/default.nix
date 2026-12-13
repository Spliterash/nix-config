{
  config,
  lib,
  pkgs,
  inputs,
  username,
  ...
}@allInputs:
let
  vm = import ./vm.nix allInputs;
  orca = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.orca;
in
{
  imports = [
    ../common/system/cli.nix
  ];

  system.stateVersion = "26.05";

  microvm = {
    hypervisor = "qemu";
    vcpu = 8;
    mem = 26624;
    balloon = true;

    vsock.cid = vm.vsockCid;
    vsock.ssh.enable = true;

    interfaces = [ ];
    qemu.extraArgs = [
      "-netdev"
      "tap,id=eth0,ifname=guest0,script=no,downscript=no"
      "-device"
      "virtio-net-pci,netdev=eth0,mac=02:00:00:00:42:42"
      # microvm.nix задаёт format=raw для QEMU; -set меняет его до открытия дисков.
      "-set"
      "drive.vda.format=qcow2"
      "-set"
      "drive.vdb.format=qcow2"
      "-set"
      "drive.vdc.format=qcow2"
    ];

    shares = [
      {
        proto = "virtiofs";
        tag = "ro-store";
        source = "/nix/store";
        mountPoint = "/nix/.ro-store";
        cache = "always";
      }
      {
        proto = "virtiofs";
        tag = "avm-host";
        source = vm.hostDir;
        mountPoint = vm.hostDir;
        readOnly = true;
      }
      {
        proto = "virtiofs";
        tag = "avm-shares";
        source = vm.sharesDir;
        mountPoint = vm.sharesDir;
        posixAcl = false;
        #! virtiofsd работает от root: всё, что создаёт гость (в том числе его
        #! root), на хосте принадлежит пользователю, а устройства создать нельзя
        extraArgs = [
          "--translate-uid=squash-guest:0:1000:4294967295"
          "--translate-gid=squash-guest:0:100:4294967295"
          "--modcaps=-mknod"
        ];
      }
    ];

    preStart = lib.concatMapStringsSep "\n" (volume: ''
      if [ ! -e ${lib.escapeShellArg volume.image} ]; then
        (
          export PATH=${
            lib.makeBinPath [
              pkgs.coreutils
              pkgs.e2fsprogs
              pkgs.util-linux
              config.microvm.qemu.package
            ]
          }:$PATH
          umask ${if volume.fsType == "swap" then "077" else "022"}
          tmp=$(mktemp -d ${vm.disksDir}/.create-XXXXXX)
          trap 'rm -rf "$tmp"' EXIT
          truncate -s ${toString volume.size}M "$tmp/disk.raw"
          if [ ${lib.escapeShellArg volume.fsType} = swap ]; then
            mkswap "$tmp/disk.raw"
          else
            mkfs.ext4 -q "$tmp/disk.raw"
          fi
          qemu-img convert -f raw -O qcow2 "$tmp/disk.raw" "$tmp/disk.qcow2"
          mv "$tmp/disk.qcow2" ${lib.escapeShellArg volume.image}
        )
      fi
    '') config.microvm.volumes;

    volumes = [
      {
        image = "${vm.disksDir}/root.qcow2";
        imageType = "qcow2";
        autoCreate = false;
        mountPoint = "/";
        size = 102400;
      }
      {
        image = "${vm.disksDir}/docker.qcow2";
        imageType = "qcow2";
        autoCreate = false;
        mountPoint = "/var/lib/docker";
        size = 32768;
      }
      {
        image = "${vm.disksDir}/swap.qcow2";
        imageType = "qcow2";
        autoCreate = false;
        mountPoint = null;
        fsType = "swap";
        serial = "avm-swap";
        size = 25600;
      }
    ];
  };

  swapDevices = [ { device = "/dev/disk/by-id/virtio-avm-swap"; } ];

  networking.hostName = vm.name;
  networking.useDHCP = false;
  networking.usePredictableInterfaceNames = false;
  networking.interfaces.eth0.ipv4.addresses = [
    {
      address = vm.guest;
      prefixLength = 30;
    }
  ];
  networking.defaultGateway = {
    address = vm.gateway;
    interface = "eth0";
  };
  networking.nameservers = [ "1.1.1.1" ];
  networking.firewall.enable = false;

  programs.zsh.enableGlobalCompInit = false;

  # microvm не задаёт источник nixpkgs, а на новом диске нет channels.
  nix.nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
  environment.variables.NIX_REMOTE = "daemon";

  environment.systemPackages = [ pkgs.ffmpeg ];

  users.users.${username} = {
    isNormalUser = true;
    uid = 1000;
    linger = true;
    description = username;
    extraGroups = [
      "wheel"
      "docker"
    ];
    shell = pkgs.zsh;
  };

  security.sudo.wheelNeedsPassword = false;

  services.openssh = {
    enable = true;
    #! управление VM использует vsock (sshd-vsock.socket от systemd-ssh-generator)
    openFirewall = false;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
    authorizedKeysFiles = lib.mkForce [ "${vm.hostDir}/authorized_keys" ];
  };

  virtualisation.docker = {
    enable = true;
    storageDriver = "overlay2";
  };

  #! своего nix-daemon нет (store read-only), сборки уходят в хостовый через vsock
  systemd.sockets.host-nix-daemon = {
    wantedBy = [ "sockets.target" ];
    socketConfig = {
      ListenStream = "/nix/var/nix/daemon-socket/socket";
      SocketMode = "0666";
      Accept = true;
    };
  };
  systemd.services."host-nix-daemon@".serviceConfig = {
    ExecStart = "${lib.getExe pkgs.socat} STDIO VSOCK-CONNECT:2:${toString vm.nixDaemonPort}";
    StandardInput = "socket";
  };

  systemd.services."home-manager-${username}" = {
    wants = [ "host-nix-daemon.socket" ];
    after = [ "host-nix-daemon.socket" ];
  };

  #! список монтирований готовит хост (avm-prepare), здесь только bind на место
  systemd.services.avm-mounts = {
    wantedBy = [ "multi-user.target" ];
    after = [ "home-manager-${username}.service" ];
    unitConfig.RequiresMountsFor = [
      vm.hostDir
      vm.sharesDir
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [
      pkgs.coreutils
      pkgs.util-linux
    ];
    #! повторный запуск (avm reload) снимает и ставит только изменившиеся записи
    script = ''
      state=/run/avm-mounts.tsv
      touch $state
      sort -u ${vm.hostDir}/mounts.tsv >$state.new

      comm -23 $state $state.new | sort -t$'\t' -k2,2r |
        while IFS=$'\t' read -r name guest; do
          umount -l "$guest" || true
        done

      comm -13 $state $state.new | sort -t$'\t' -k2,2 |
        while IFS=$'\t' read -r name guest; do
          source=${vm.sharesDir}/$name
          if [ -d "$source" ]; then
            mkdir -p "$guest"
          else
            mkdir -p "$(dirname "$guest")"
            [ -e "$guest" ] || touch "$guest"
          fi
          mount --bind "$source" "$guest"
          if [[ $name == *:ro ]]; then
            mount -o remount,bind,ro "$guest"
          fi
        done

      mv $state.new $state
    '';
    reload = config.systemd.services.avm-mounts.script;
  };

  systemd.services.orca = {
    description = "Orca remote agent sessions";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    requires = [ "avm-mounts.service" ];
    after = [
      "network-online.target"
      "avm-mounts.service"
    ];
    environment = {
      # Использовать тот же файл авторизации agy, что и при входе через SSH.
      AGY_CLI_FORCE_FILE_TOKEN_STORAGE = "1";
      HOME = "/home/${username}";
      XDG_RUNTIME_DIR = "/run/user/${toString config.users.users.${username}.uid}";
      DBUS_SESSION_BUS_ADDRESS = "unix:path=/run/user/${toString config.users.users.${username}.uid}/bus";
    };
    serviceConfig = {
      User = username;
      WorkingDirectory = "/home/${username}";
      ExecStart = "${
        lib.getExe config.users.users.${username}.shell
      } -lc 'exec ${lib.getExe' orca "orca"} serve --supervise --no-pairing --bind 0.0.0.0 --port 6768 --refuse-public'";
      Restart = "on-failure";
      RestartSec = 10;
      TimeoutStopSec = 90;
      KillMode = "process";
      UMask = "0077";
    };
  };

  home-manager.users.${username} = {
    home.stateVersion = "26.05";
    imports = [ ../common/home/cli.nix ];
    home.packages = [ inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli ];
    programs.gpg = {
      enable = true;
      settings.no-autostart = true;
      publicKeys = [ { source = "${vm.hostDir}/gpg-public-keys"; } ];
    };
    systemd.user.sockets.host-gpg-agent = {
      Socket = {
        ListenStream = "%t/gnupg/S.gpg-agent";
        SocketMode = "0600";
        DirectoryMode = "0700";
        Accept = true;
      };
      Install.WantedBy = [ "sockets.target" ];
    };
    systemd.user.services."host-gpg-agent@".Service = {
      ExecStart = "${lib.getExe pkgs.socat} STDIO VSOCK-CONNECT:2:${toString vm.gpgAgentPort}";
      StandardInput = "socket";
    };
    #! в госте нет чекаута флейка, на который смотрит mkOutOfStoreSymlink
    xdg.configFile."shell/".source = lib.mkForce ../common/home/shell/scripts;
    #! compaudit обходит все completion-каталоги в /nix/store, а он на общей FS
    programs.zsh.completionInit = "autoload -U compinit && compinit -C";
  };
}
