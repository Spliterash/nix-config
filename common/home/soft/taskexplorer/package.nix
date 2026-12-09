{
  lib,
  stdenv,
  obtainium,
  autoPatchelfHook,
  bzip2,
  dbus,
  fontconfig,
  freetype,
  glib,
  libglvnd,
  libkrb5,
  libx11,
  libxcb,
  makeWrapper,
  openssl,
  wayland,
  xz,
  zlib,
  zstd,
}:

stdenv.mkDerivation {
  pname = "taskexplorer";
  inherit (obtainium.taskexplorer) src version;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [
    bzip2
    dbus
    fontconfig
    freetype
    glib
    libglvnd
    libkrb5
    libx11
    libxcb
    wayland
    xz
    zlib
    zstd
  ];

  unpackCmd = ''tar -xzf "$curSrc"'';
  sourceRoot = "TaskExplorer";
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    # The binary uses Qt private symbols; keep the bundled Qt and its plugins together.
    mkdir -p "$out/libexec"
    cp -r . "$out/libexec/TaskExplorer"
    mkdir -p "$out/bin"
    makeWrapper "$out/libexec/TaskExplorer/TaskExplorer" "$out/bin/TaskExplorer" \
      --unset QT_PLUGIN_PATH \
      --unset QT_QPA_PLATFORMTHEME \
      --set-default QT_QPA_PLATFORM xcb \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ openssl ]}"

    runHook postInstall
  '';

  preFixup = ''
    addAutoPatchelfSearchPath "$out/libexec/TaskExplorer"
  '';

  meta = {
    description = "Advanced task manager and process explorer for Linux and Windows";
    homepage = "https://github.com/DavidXanatos/TaskExplorer";
    license = lib.licenses.gpl3Only;
    maintainers = [ ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "TaskExplorer";
  };
}
