{ ... }:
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
}
