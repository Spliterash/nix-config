{ inputs, pkgs, ... }:
{
  # Свал-очка
  home.packages = with pkgs; [
    bruno
    (callPackage ../../packages/sniffcraft.nix { })
    atlas
    (callPackage ../../packages/photocraft.nix { })
  ];
  programs.libreoffice.enable = true;
}
