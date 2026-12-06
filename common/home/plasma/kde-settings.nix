{
  pkgs,
  inputs,
  ...
}:
#? non-specific KDE settings, used by KDE apps even without KDE itself
{
  imports = [
    inputs.plasma-manager.homeModules.plasma-manager
  ];
  home.packages = [
    pkgs.plasmusic-toolbar
  ];

  programs.plasma = {
    enable = true;
    overrideConfig = false;
    configFile = {
      "kdeglobals"."General"."TerminalApplication" = "wezterm";
      "kdeglobals"."General"."TerminalService" = "org.wezfurlong.wezterm.desktop";
      # "kdeglobals"."PreviewSettings"."EnableRemoteFolderThumbnail" = true;
      "kdeglobals"."PreviewSettings"."MaximumRemoteSize" = 1073741824; # 1 GiB

      #? kde file portal settings
      "kdeglobals"."KFileDialog Settings"."Show hidden files" = true;
      "dolphinrc"."General"."ShowFullPath" = true;
      "dolphinrc"."General"."BrowseThroughArchives" = true;
      # TODO: "dolphinrc"."UiSettings"."ColorScheme" = "";
      "dolphinrc"."UiSettings"."ColorScheme" = "BreezeDark";
      "dolphinrc"."DetailsMode"."PreviewSize" = 16;

      "kdeglobals"."KDE"."ShowDeleteCommand" = true;
      "kdeglobals"."KDE Action Restrictions"."action/movetotrash" = false;
      "kdeglobals"."KDE Action Restrictions"."action/trash" = false;
      "kdeglobals"."Shortcuts"."DeleteFile" = null;
      "dolphinrc"."Shortcuts"."DeleteFile" = "Del; Shift+Del";
      "plasmashellrc"."Shortcuts"."DeleteFile" = "Del; Shift+Del";
      "kdeglobals"."Shortcuts"."MoveToTrash" = "none";
      # Dolphin добавляет Del к действию корзины даже при пустом стандартном хоткее.
      "dolphinrc"."Shortcuts"."movetotrash" = "none";
      "kiorc"."Confirmations"."ConfirmDelete" = true;
    };
  };
}
