{
  lib,
  rustPlatform,
  fetchurl,
  pkg-config,
  wrapGAppsHook4,
  gtk4,
  wl-clipboard,
  ydotool,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "emojipick";
  version = "0.1.6";

  src = fetchurl {
    url = "https://static.crates.io/crates/emojipick/emojipick-${finalAttrs.version}.crate";
    name = "emojipick-${finalAttrs.version}.tar.gz";
    hash = "sha256-dwlfe/3HOWJAcZl8S9oZLAkmoqvnAD09b6sspvOzKew=";
  };
  cargoHash = "sha256-DenS9bhAo/qnrGnwxRzD1JOI8gJZk2Q+HnV+vOWSYSw=";

  nativeBuildInputs = [
    pkg-config
    wrapGAppsHook4
  ];
  buildInputs = [ gtk4 ];

  postInstall = ''
    install -Dm644 org.emojipick.Emojipick.desktop -t "$out/share/applications"
    install -Dm644 org.emojipick.Emojipick.svg -t "$out/share/icons/hicolor/scalable/apps"
  '';

  preFixup = ''
    gappsWrapperArgs+=(--prefix PATH : ${
      lib.makeBinPath [
        wl-clipboard
        ydotool
      ]
    })
  '';

  meta = {
    description = "Emoji picker for KDE Plasma on Wayland";
    homepage = "https://github.com/guitaripod/emojipick";
    license = lib.licenses.gpl3Only;
    mainProgram = "emojipick";
    platforms = lib.platforms.linux;
  };
})
