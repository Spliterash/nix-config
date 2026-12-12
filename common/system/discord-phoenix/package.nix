{
  lib,
  obtainium,
  brotli,
  buildFHSEnv,
  fetchurl,
  makeDesktopItem,
  stdenvNoCC,
  writeShellScript,
  sunbirdHome ? null,
  sunbirdLoader ? null,
}:
let
  pname = "discord-phoenix";
  inherit (obtainium.discord-phoenix) version;
  unwrapped = stdenvNoCC.mkDerivation {
    pname = "${pname}-unwrapped";
    inherit version;

    inherit (obtainium.discord-phoenix) src;

    nativeBuildInputs = [ brotli ];
    dontUnpack = true;
    dontStrip = true;
    dontPatchELF = true;

    installPhase = ''
      runHook preInstall

      mkdir "$out"
      brotli --decompress --stdout "$src" |
        tar --extract --directory "$out" --strip-components=1 files
      test -x "$out/bin/${pname}"

      runHook postInstall
    '';

    meta = {
      description = "Discord's native Phoenix client";
      homepage = "https://discord.com/";
      license = lib.licenses.unfree;
      platforms = [ "x86_64-linux" ];
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    };
  };
  icon = fetchurl {
    name = "${pname}.png";
    url = "https://cdn.prod.website-files.com/6257adef93867e50d84d30e2/62fddf0fde45a8baedcc7ee5_847541504914fd33810e70a0ea73177e%20(2)-1.png";
    hash = "sha256-EYSLXxyKfylMYhHC8NDcg6iii/4e8IKajaz99HXF5aI=";
  };
  appId = "com.discord.libdiscord";
  desktopItem = makeDesktopItem {
    name = appId;
    desktopName = if sunbirdLoader == null then "Discord Phoenix" else "Discord Phoenix (Sunbird)";
    exec = "${pname} %U";
    icon = appId;
    mimeTypes = [ "x-scheme-handler/discord" ];
    categories = [
      "Network"
      "InstantMessaging"
    ];
    startupWMClass = appId;
  };
in
buildFHSEnv {
  inherit pname version;

  targetPkgs =
    p: with p; [
      stdenv.cc.cc.lib
      alsa-lib
      libpulseaudio
      libxkbcommon
      wayland
      vulkan-loader
      libGL
      pipewire
      libva
      nspr
      nss
      cairo
      cups
      expat
      libgbm
      libx11
      libxext
      libxcomposite
      libxdamage
      libxfixes
      libxrandr
      pango
      libdrm
      libxcb
      libxshmfence
      libxtst
      libxscrnsaver
      libxcursor
      libxrender
      libxi
      gtk3
      #? libcef.so links atk/atk-bridge/atspi; without them CEF (captcha, activities) is a blank square
      at-spi2-core
      glib
      dbus
      systemdLibs
      libnotify
      pciutils
      fontconfig
      freetype
      #? sunbird dlopens libcurl.so.4 for its plugin catalog
      curl.out
    ];

  runScript = writeShellScript "${pname}-launch" ''
    ${lib.optionalString (sunbirdHome != null) ''
      export PHOENIX_HOME=${lib.escapeShellArg sunbirdHome}
    ''}
    ${lib.optionalString (sunbirdLoader != null) ''
      export LD_PRELOAD="${sunbirdLoader}''${LD_PRELOAD:+:$LD_PRELOAD}"
    ''}
    # Phoenix хранит токен в secrets.json (0600) без доступа к KeePassXC.
    exec "${unwrapped}/bin/${pname}" --secrets file "$@"
  '';

  extraInstallCommands = ''
    mkdir --parents "$out/share/icons/hicolor/32x32/apps"
    ln --symbolic "${desktopItem}/share/applications" "$out/share/applications"
    install --mode=444 "${icon}" "$out/share/icons/hicolor/32x32/apps/${appId}.png"
  '';

  passthru = {
    inherit appId unwrapped;
    sandboxProfile = "discord";
  };
  meta = unwrapped.meta // {
    mainProgram = pname;
  };
}
