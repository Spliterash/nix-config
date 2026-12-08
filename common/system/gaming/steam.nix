{ pkgs, ... }:
{
  programs = {
    steam = {
      enable = true;
      extraCompatPackages = with pkgs; [
        proton-ge-bin
      ];
    };
    gamemode.enable = true;
  };
  services.wivrn = {
    enable = true;
    openFirewall = true;
    autoStart = true;
    # package = pkgs.wivrn.override { cudaSupport = true; };
  };
}
