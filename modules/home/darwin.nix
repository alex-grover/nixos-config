{
  pkgs,
  inputs,
  system,
  ...
}:
{
  home.packages = [
    pkgs.spotify
  ];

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

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings."github.com" = {
      AddKeysToAgent = "yes";
      IdentityFile = "~/.ssh/id_ed25519";
      UseKeychain = "yes";
    };
  };

  home.file = {
    ".agents/skills" = {
      source = ../../skills;
      recursive = true;
    };
    ".hushlogin".text = "";
  };
}
