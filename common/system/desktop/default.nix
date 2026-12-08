{
  pkgs,
  lib,
  username,
  ...
}:
{
  imports = [ ./spectacle ];

  # Enable the X11 windowing system.
  # You can disable this if you're only using the Wayland session.
  services.xserver.enable = false;
  # Enable the KDE Plasma Desktop Environment.
  services.displayManager.sddm.enable = true;
  services.displayManager.sddm.settings.General.Numlock = "on";
  services.desktopManager.plasma6.enable = true;
  security.pam.services.sddm.kwallet.enable = false;
  security.pam.services.login.kwallet.enable = lib.mkForce false;
  security.pam.services.kde.kwallet.enable = lib.mkForce false;
  # Автологин без экрана входа. SDDM сам пропускает выбор юзера и сразу грузит
  # единственную сессию (Plasma 6). В VM свой autoLogin внутри vmVariant
  # (build-vm.nix) — он этот блок не отменяет, оба про одного юзера.
  services.displayManager.autoLogin = {
    enable = true;
    user = username;
  };

  # Sound. Stolen from Владик
  security.rtkit.enable = true;
  services.pipewire.enable = true;

  # Enable CUPS to print documents.
  services.printing.enable = true;

  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  programs.kdeconnect.enable = true;
  environment.plasma6.excludePackages = [
    pkgs.kdePackages.kate
  ];

  xdg.mime.defaultApplications = lib.genAttrs [
    "text/*"
    "application/json"
    "application/json5"
    "application/*+json"
    "application/yaml"
    "application/*+yaml"
    "application/toml"
    "application/xml"
    "application/xml-dtd"
    "application/xml-external-parsed-entity"
    "application/xsd"
    "application/xslt+xml"
    "application/sql"
    "application/javascript"
    "application/ecmascript"
    "application/typescript"
    "application/x-shellscript"
    "application/x-fishscript"
    "application/x-nuscript"
    "application/x-powershell"
    "application/x-perl"
    "application/x-php"
    "application/x-ruby"
    "application/x-zerosize"
  ] (_: [ "code.desktop" ]);
}
