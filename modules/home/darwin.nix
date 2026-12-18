{ pkgs, ... }:
{
  imports = [ ./pi-coding-agent.nix ];

  home.packages = [
    pkgs.spotify
  ];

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
    settings."tangled.org" = {
      User = "git";
      IdentityFile = "~/.ssh/id_mldsa44_ed25519";
      IdentitiesOnly = "yes";
    };
  };

  services.ssh-agent.enable = true;

  home.file.".hushlogin".text = "";
}
