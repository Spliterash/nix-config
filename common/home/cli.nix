{ ... }:
{
  imports = [
    ./shell/zsh.nix
    ./shell/aliases.nix
    ./shell/fzf.nix
    ./git.nix
    ./soft/yazi
    ./soft/llm.nix
  ];

  programs.zellij.enable = true;
}
