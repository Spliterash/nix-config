{ pkgs, ... }:
{
  imports = [
    ./jetbrains/idea.nix
    ./sourcegit
  ];

  home.packages = with pkgs; [
    bruno
    atlas
  ];
}
