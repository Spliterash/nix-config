{ username, ... }:
{
  xdg.mime.addedAssociations."application/x-shellscript" = [ "org.wezfurlong.wezterm.desktop" ];
  xdg.terminal-exec = {
    enable = true;
    settings.default = [ "org.wezfurlong.wezterm.desktop" ];
  };

  home-manager.users.${username} = {
    programs.zsh.shellAliases = {
      wt = "wezterm start --cwd ./";
    };
    programs.wezterm = {
      enable = true;
      extraConfig = builtins.readFile ./wezterm.lua;
    };
    programs.plasma = {
      configFile = {
        "kdeglobals"."General"."TerminalApplication" = "wezterm";
        "kdeglobals"."General"."TerminalService" = "org.wezfurlong.wezterm.desktop";
      };
      # Ctrl+Alt+T → WezTerm instead of the default terminal. Konsole's .desktop
      # ships X-KDE-Shortcuts=Ctrl+Alt+T, so that binding wins regardless of
      # TerminalApplication/TerminalService. Clear Konsole's _launch, then assign
      # the same keys to WezTerm's .desktop.
      shortcuts = {
        "services/org.kde.konsole.desktop"."_launch" = "none";
        "services/org.wezfurlong.wezterm.desktop"."_launch" = "Ctrl+Alt+T";
      };
    };
  };
}
