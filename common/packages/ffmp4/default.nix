{
  ffmpeg-full,
  lib,
  writeShellApplication,
}:
let
  defaults = {
    bitrate = "10M";
    track = 1;
    maxFps = 60;
    device = "/dev/dri/renderD128";
    outputSuffix = ".ff.mp4";
  };
in
writeShellApplication {
  name = "ffmp4";
  runtimeInputs = [ ffmpeg-full ];
  text = ''
    default_bitrate=${lib.escapeShellArg defaults.bitrate}
    default_track=${toString defaults.track}
    max_fps=${toString defaults.maxFps}
    default_device=${lib.escapeShellArg defaults.device}
    output_suffix=${lib.escapeShellArg defaults.outputSuffix}
    ${builtins.readFile ./encode.sh}
  '';
  meta.mainProgram = "ffmp4";
  passthru = { inherit defaults; };
}
