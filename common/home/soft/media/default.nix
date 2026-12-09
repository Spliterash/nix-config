{ pkgs, ... }: {
  home.packages = with pkgs; [
    ffmpeg-full
    (callPackage ./ffmp4 { })
    (callPackage ./ffmp4/gui.nix { })
    (callPackage ./photocraft.nix { })
    qbittorrent
  ];
  programs = {
    obs-studio = {
      enable = true;
      plugins = with pkgs.obs-studio-plugins; [
        obs-vaapi
        obs-vkcapture
        obs-pipewire-audio-capture
      ];
    };

    yt-dlp = {
      enable = true;
    };

    mpv = {
      enable = true;
      scripts = with pkgs.mpvScripts; [
        mpris
      ];
    };
  };
}
