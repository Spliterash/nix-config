{
  inputs,
  pkgs,
  lib,
  ...
}:
let
  llm = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  home.packages = [
    llm.claude-code
    llm.codex
    llm.openspec
    llm.openspecui
    llm.opencode
    llm.omp
    llm.orca
    pkgs.bubblewrap
  ];

  home.shellAliases = {
    grok = lib.concatStringsSep " " [
      "ANTHROPIC_DEFAULT_SONNET_MODEL=grok-4.6"
      "ANTHROPIC_DEFAULT_OPUS_MODEL=grok-4.6"
      "ANTHROPIC_DEFAULT_HAIKU_MODEL=grok-4.6"
      "ANTHROPIC_DEFAULT_FABLE_MODEL=grok-4.6"
      "ANTHROPIC_MODEL=grok-4.6"
      "CLAUDE_CODE_MAX_CONTEXT_TOKENS=500000"
      "claude"
    ];
    deepseek = lib.concatStringsSep " " [
      "ANTHROPIC_DEFAULT_SONNET_MODEL=deepseek-v4-flash"
      "ANTHROPIC_DEFAULT_OPUS_MODEL=deepseek-v4-pro"
      "ANTHROPIC_DEFAULT_HAIKU_MODEL=deepseek-v4-flash"
      "ANTHROPIC_DEFAULT_FABLE_MODEL=deepseek-v4-pro"
      "ANTHROPIC_MODEL=deepseek-v4-flash"
      "CLAUDE_CODE_MAX_CONTEXT_TOKENS=1000000"
      "claude"
    ];
    gpt = lib.concatStringsSep " " [
      "ANTHROPIC_DEFAULT_HAIKU_MODEL=gpt-5.6-luna"
      "ANTHROPIC_DEFAULT_SONNET_MODEL=gpt-5.6-terra"
      "ANTHROPIC_DEFAULT_OPUS_MODEL=gpt-5.6-sol"
      "ANTHROPIC_DEFAULT_FABLE_MODEL=gpt-5.6-sol"
      "ANTHROPIC_MODEL=gpt-5.6-sol"
      "CLAUDE_CODE_MAX_CONTEXT_TOKENS=1000000"
      "claude"
    ];
  };
}
