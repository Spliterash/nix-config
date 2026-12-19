{ pkgs, ... }:
{
  home.packages = [
    (pkgs.callPackage ./freesmlauncher.nix { })
    (pkgs.callPackage ./sniffcraft.nix { })
    pkgs.blockbench
  ];
}
