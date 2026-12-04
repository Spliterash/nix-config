{ pkgs, ... }: {
  home.packages = with pkgs; [
    ffmpeg-full
    (callPackage ../../packages/ffmp4/gui.nix { })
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
