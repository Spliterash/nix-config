{
  ffmpeg-full,
  gawk,
  lib,
  writeShellApplication,
}:
let
  defaults = {
    bitrate = "10M";
    resolution = "1080p";
    track = 1;
    maxFps = 60;
    device = "/dev/dri/renderD128";
    outputSuffix = ".ff.mp4";
  };
in
writeShellApplication {
  name = "ffmp4";
  runtimeInputs = [
    ffmpeg-full
    gawk
  ];
  text = ''
    default_bitrate=${lib.escapeShellArg defaults.bitrate}
    default_resolution=${lib.escapeShellArg defaults.resolution}
    default_track=${toString defaults.track}
    max_fps=${toString defaults.maxFps}
    default_device=${lib.escapeShellArg defaults.device}
    output_suffix=${lib.escapeShellArg defaults.outputSuffix}
    ${builtins.readFile ./encode.sh}
  '';
  meta.mainProgram = "ffmp4";
  passthru = { inherit defaults; };
}
