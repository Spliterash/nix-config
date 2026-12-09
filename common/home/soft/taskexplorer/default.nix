{ pkgs, ... }:
{
  home.packages = [ (pkgs.callPackage ./package.nix { }) ];

  # Auto-detection checks the Windows registry; explicit dark mode keeps process colors off row backgrounds.
  programs.plasma.dataFile."Xanasoft/TaskExplorer/TaskExplorer.ini" = {
    MainWindow.DarkTheme = 1;
    Options.ShowGrid = false;
  };

  programs.plasma.hotkeys.commands.taskexplorer = {
    name = "Task Explorer";
    key = "Ctrl+Shift+Esc";
    command = "TaskExplorer";
  };
  programs.plasma.shortcuts."services/org.kde.plasma-systemmonitor.desktop"."_launch" = "none";
}
