{
  pkgs,
  inputs,
  user,
  ...
}:
let
  keys = import ../lib/keys.nix;
in
{
  imports = [
    inputs.agenix.nixosModules.default
    inputs.rex.nixosModules.default
  ];

  age.identityPaths = [ "/var/lib/agenix/identity.agekey" ];

  services.rex.loginServer = {
    enable = true;
    tailscaleServe.enable = true;
    accounts.${user}.principals = [ "tailscale:hello@alexgrover.me" ];
  };

  time.timeZone = "America/New_York";

  nix.gc.automatic = true;

  security.sudo.wheelNeedsPassword = false;

  services.openssh = {
    enable = true;
    hostKeys = [
      {
        type = "mldsa44-ed25519";
        path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
      }
    ];
    settings = {
      KexAlgorithms = [
        "mlkem768x25519-sha256"
        "sntrup761x25519-sha512"
      ];
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ user ];
      PrintLastLog = "no";
    };
  };

  services.tailscale = {
    enable = true;
    # Remove this override once nixpkgs-unstable ships Tailscale 1.106.3 or newer.
    package = inputs.nixpkgs-master.legacyPackages.${pkgs.stdenv.hostPlatform.system}.tailscale;
  };

  users = {
    mutableUsers = false;
    users.${user} = {
      isNormalUser = true;
      shell = pkgs.fish;
      extraGroups = [ "wheel" ];
      openssh.authorizedKeys.keys = builtins.attrValues keys.ssh;
    };
  };
}
