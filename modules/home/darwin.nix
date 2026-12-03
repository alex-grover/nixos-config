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
    package = pkgs.openssh;
    enableDefaultConfig = false;
    extraOptionOverrides.IgnoreUnknown = "UseKeychain";
    settings."*".AddKeysToAgent = "yes";
    settings."github.com" = {
      IdentityFile = "~/.ssh/id_ed25519";
      UseKeychain = "yes";
    };
  };

  services.ssh-agent.enable = true;

  home.file = {
    ".agents/skills" = {
      source = ../../skills;
      recursive = true;
    };
    ".hushlogin".text = "";
  };
}
