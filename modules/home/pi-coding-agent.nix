{
  pkgs,
  inputs,
  system,
  ...
}:
{
  programs.pi-coding-agent = {
    enable = true;
    package = inputs.pi.packages.${system}.default;
    extraPackages = [ pkgs.nodejs ];
    settings = {
      defaultProvider = "vercel-ai-gateway";
      defaultModel = "openai/gpt-6.2-sol-fast";
      defaultThinkingLevel = "high";
      packages = [
        "npm:pi-web-access@0.33.0"
      ];
      theme = "dark";
      tuiMode = "regular";
    };
  };

  home.file.".agents/skills" = {
    source = ../../skills;
    recursive = true;
  };
}
