{ pkgs, ... }:
{
  # Свал-очка
  home.packages = with pkgs; [
    bruno
    (callPackage ../../packages/sniffcraft.nix { })
    atlas
    (callPackage ../../packages/photocraft.nix { })
    (callPackage ../../packages/taskexplorer.nix { })
    qbittorrent
  ];

  # Auto-detection checks the Windows registry; explicit dark mode keeps process colors off row backgrounds.
  programs.plasma.dataFile."Xanasoft/TaskExplorer/TaskExplorer.ini" = {
    MainWindow.DarkTheme = 1;
    Options.ShowGrid = false;
  };
  programs.libreoffice.enable = true;
}
