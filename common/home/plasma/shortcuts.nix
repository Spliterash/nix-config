{ ... }:
{
  #? https://github.com/nix-community/plasma-manager
  #? https://nix-community.github.io/plasma-manager/options.xhtml
  programs.plasma = {
    shortcuts = {
      "plasmashell"."activate application launcher" = "Meta";
    };
  };
}
