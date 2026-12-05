{ user, ... }:
{
  home-manager.users.${user}.imports = [ ../../modules/home/pi-coding-agent.nix ];

  system.stateVersion = "26.11";

  boot.loader = {
    grub.enable = false;
    generic-extlinux-compatible.enable = true;
  };

  fileSystems."/" = {
    device = "/dev/disk/by-label/NIXOS_SD";
    fsType = "ext4";
  };

  zramSwap.enable = true;
}
