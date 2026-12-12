{
  pkgs,
  lib,
  username,
  ...
}:
let
  schemes = [
    "x-scheme-handler/http"
    "x-scheme-handler/https"
  ];
in
{
  #? handlr сначала отдаёт ссылки приложениям по регуляркам из handlr.toml, остальное — в браузер
  xdg.mime.defaultApplications = lib.genAttrs schemes (_: [
    "handlr.desktop"
    "firefox.desktop"
  ]);

  home-manager.users.${username} = {
    home.packages = [ pkgs.handlr-regex ];

    #? handlr ships no .desktop file
    xdg.desktopEntries.handlr = {
      name = "handlr - URL Handler";
      exec = "handlr open %u";
      icon = "internet-web-browser";
      terminal = false;
      noDisplay = true;
      mimeType = schemes;
    };

    #! catch-all обязателен: без него handlr отдаст ссылку по mime самому себе
    xdg.configFile."handlr/handlr.toml".text = lib.mkAfter /* toml */ ''
      [[handlers]]
      exec = "firefox %u"
      regexes = ['.*']
    '';
  };
}
