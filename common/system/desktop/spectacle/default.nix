{ username, ... }:
{
  nixpkgs.overlays = [
    (_final: prev: {
      kdePackages = prev.kdePackages.overrideScope (
        _kdeFinal: kdePrev: {
          spectacle =
            (kdePrev.spectacle.override {
              tesseractLanguages = [
                "eng"
                "rus"
              ];
            }).overrideAttrs
              (old: {
                patches = (old.patches or [ ]) ++ [
                  ./edit-active-window.patch
                  ./select-monitor.patch
                ];
              });
        }
      );
    })
  ];

  home-manager.users.${username}.programs.plasma = {
    configFile = {
      "spectaclerc"."General"."autoSaveImage" = false;
      "spectaclerc"."General"."clipboardGroup" = "PostScreenshotCopyImage";
      "spectaclerc"."General"."launchAction" = "UseLastUsedCapturemode";
      "spectaclerc"."General"."ocrLanguages" = "eng,rus";
      "spectaclerc"."GuiConfig"."captureMode" = 0;
      "spectaclerc"."GuiConfig"."quitAfterSaveCopyExport" = true;
      # KConfig хранит VideoPlatform::MP4_H264 как число: 1 << 1.
      "spectaclerc"."VideoSave"."preferredVideoFormat" = 2;
    };
    shortcuts."services/org.kde.spectacle.desktop" = {
      "ActiveWindowScreenShot" = "Ctrl+Print";
      "CurrentMonitorScreenShot" = "";
      "FullScreenScreenShot" = "none";
      "OpenWithoutScreenshot" = "";
      "RecordRegion" = "Shift+Print";
      "RecordScreen" = "none";
      "RecordWindow" = "none";
      "RectangularRegionScreenShot" = "Print";
      "WindowUnderCursorScreenShot" = "none";
      "_launch" = "none";
    };
  };
}
