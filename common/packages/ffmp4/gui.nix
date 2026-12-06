{
  callPackage,
  ffmpeg-full,
  kdePackages,
  lib,
  pkg-config,
  stdenv,
}:
let
  ffmp4 = callPackage ./. { };
  inherit (ffmp4) defaults;
in
stdenv.mkDerivation {
  pname = "ffmp4-gui";
  version = "1";
  dontUnpack = true;

  nativeBuildInputs = [
    pkg-config
    kdePackages.wrapQtAppsHook
  ];
  buildInputs = [
    ffmpeg-full
    kdePackages.qtbase
    kdePackages.qtwayland
  ];

  buildPhase = ''
    runHook preBuild
    $CXX -std=c++17 -Wall -Wextra \
      -DFFMP4_COMMAND='"${lib.getExe ffmp4}"' \
      -DFFMP4_DEFAULT_BITRATE='"${defaults.bitrate}"' \
      -DFFMP4_DEFAULT_RESOLUTION='"${defaults.resolution}"' \
      -DFFMP4_DEFAULT_TRACK=${toString defaults.track} \
      -DFFMP4_MAX_FPS=${toString defaults.maxFps} \
      -DFFMP4_DEFAULT_DEVICE='"${defaults.device}"' \
      -DFFMP4_OUTPUT_SUFFIX='"${defaults.outputSuffix}"' \
      -o ffmp4-gui ${./dialog.cpp} $(pkg-config --cflags --libs Qt6Widgets libavutil)
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 ffmp4-gui "$out/bin/ffmp4-gui"
    mkdir -p "$out/share/kio/servicemenus"
    menu="$out/share/kio/servicemenus/ffmp4.desktop"
    substitute ${./ffmp4.desktop} "$menu" --replace-fail @out@ "$out"
    chmod +x "$menu"
    runHook postInstall
  '';
  meta.mainProgram = "ffmp4-gui";
}
