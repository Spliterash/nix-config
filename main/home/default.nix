{ ... }:
{
  home.stateVersion = "26.05";

  services.easyeffects = {
    preset.input = "MicCall40";
    settings = {
      EffectsPipelines = {
        processAllInputs = true;
        inputInactivityTimerEnable = true;
        inputInactivityTimeout = 3;
      };
      StreamInputs.useDefaultInputDevice = true;
      StreamOutputs.useDefaultOutputDevice = true;
    };
  };

  imports = [
    ../../common/home

    # ./soft/ollama.nix
    ./mouse.nix
    ./power.nix
  ];
}
