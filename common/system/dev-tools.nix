{
  config,
  lib,
  pkgs,
  ...
}:
{
  # Java
  programs.java = {
    enable = true;
    # Нативы из Maven (lwjgl, физика) собраны под обычный Linux и ищут libstdc++ и прочее в системе;
    # nix-ld им не поможет — JVM из Nix. JDK получает тот же список библиотек, что nix-ld.
    package = pkgs.zulu25.overrideAttrs (old: {
      postFixup = (old.postFixup or "") + ''
        for bin in $out/bin/*; do
          wrapProgram "$bin" --suffix LD_LIBRARY_PATH : ${lib.makeLibraryPath config.programs.nix-ld.libraries}
        done
      '';
    });
  };

  # Python UV path
  environment.localBinInPath = true;

  # Node.js
  environment.systemPackages = with pkgs; [
    nodejs_24
    bun

    # Python
    python313
    python313Packages.pip
    python313Packages.virtualenv
    uv
  ];
}
