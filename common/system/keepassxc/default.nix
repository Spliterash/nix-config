{ pkgs, username, ... }:
{
  #? «Запомнить» в запросе Secret Service по умолчанию живёт до перезапуска клиента; патч хранит его в записи по пути бинарника из стора
  nixpkgs.overlays = [
    (_: prev: {
      keepassxc = prev.keepassxc.overrideAttrs (old: {
        patches = old.patches ++ [ ./remember-exe.patch ];
      });
    })
  ];

  # polkit берёт действия только из системного профиля: без этого Quick Unlock
  # KeePassXC (действие org.keepassxc.KeePassXC.unlockDatabase) получает отказ.
  environment.systemPackages = [ pkgs.keepassxc ];

  home-manager.users.${username} = {
    programs.keepassxc = {
      enable = true;
      autostart = true;
      settings = {
        General.ConfigVersion = 2;
        Browser = {
          Enabled = true;
          BestMatchOnly = true;
          AlwaysAllowAccess = true;
          AlwaysAllowUpdate = true;
          UpdateBinaryPath = false;
          Browser_AllowLocalhostWithPasskeys = true;
        };
        GUI = {
          AdvancedSettings = true;
          CheckForUpdates = false;
          ColorPasswords = true;
          CompactMode = true;
          MinimizeOnClose = true;
          MinimizeOnStartup = true;
          ShowTrayIcon = true;
        };
        Security = {
          LockDatabaseIdleSeconds = 3600;
          LockDatabaseScreenLock = false;
        };
        PasswordGenerator = {
          Length = 32;
          SpecialChars = false;
        };
        FdoSecrets.Enabled = true;
        SSHAgent.Enabled = true;
      };
    };
  };
}
