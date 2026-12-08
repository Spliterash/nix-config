{
  inputs,
  pkgs,
  specialArgs,
  ...
}:
{
  imports = [
    ./nix.nix
    ./dev-tools.nix
    ./nix-ld.nix
    # Comma
    inputs.nix-index-database.nixosModules.default
    # HomeManaaer
    inputs.home-manager.nixosModules.home-manager
  ];

  programs.nix-index-database.comma.enable = true;
  programs.zsh.enable = true;
  environment.systemPackages = with pkgs; [
    git
    git-lfs
    jq
    yq-go
  ];

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    extraSpecialArgs = specialArgs;
    backupCommand = pkgs.writeShellScript "home-manager-backup" ''
      exec ${pkgs.coreutils}/bin/mv --backup=numbered -T -- "$1" "$1.backup"
    '';
  };
}
