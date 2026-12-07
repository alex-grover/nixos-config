{
  config,
  pkgs,
  inputs,
  user,
  email,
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
  age.secrets.smtp.file = ../secrets/smtp.age;

  programs.msmtp = {
    enable = true;
    setSendmail = true;
    accounts.default = {
      auth = true;
      tls = true;
      tls_starttls = true;
      host = "smtp.mail.me.com";
      port = 587;
      user = email;
      passwordeval = "cat ${config.age.secrets.smtp.path}";
      from = email;
    };
  };

  services.rex.loginServer = {
    enable = true;
    tailscaleServe.enable = true;
    accounts.${user}.principals = [ "tailscale:${email}" ];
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
