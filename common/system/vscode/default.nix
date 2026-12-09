{
  pkgs,
  lib,
  flakePath,
  username,
  ...
}:
let
  vscodeConfigDir = "${flakePath}/common/system/vscode";
in
{
  # LSP и форматтер для nix-ide (settings.json: nix.serverPath = "nixd").
  environment.systemPackages = with pkgs; [
    nixd
    nixfmt
  ];

  xdg.mime.defaultApplications = lib.genAttrs [
    "text/*"
    "application/json"
    "application/json5"
    "application/*+json"
    "application/yaml"
    "application/*+yaml"
    "application/toml"
    "application/xml"
    "application/xml-dtd"
    "application/xml-external-parsed-entity"
    "application/xsd"
    "application/xslt+xml"
    "application/sql"
    "application/javascript"
    "application/ecmascript"
    "application/typescript"
    "application/x-shellscript"
    "application/x-fishscript"
    "application/x-nuscript"
    "application/x-powershell"
    "application/x-perl"
    "application/x-php"
    "application/x-ruby"
    "application/x-zerosize"
  ] (_: [ "code.desktop" ]);

  home-manager.users.${username} =
    { config, ... }:
    {
      programs.vscode = {
        enable = true;
        package = pkgs.vscode;

        profiles.default.extensions = with pkgs.vscode-extensions; [
          jnoortheen.nix-ide
        ];
      };

      home.sessionVariables = {
        EDITOR = "code --wait";
        VISUAL = "code --wait";
      };

      xdg.configFile."Code/User/settings.json".source =
        config.lib.file.mkOutOfStoreSymlink "${vscodeConfigDir}/settings.json";
      xdg.configFile."Code/User/keybindings.json".source =
        config.lib.file.mkOutOfStoreSymlink "${vscodeConfigDir}/keybindings.json";
    };
}
