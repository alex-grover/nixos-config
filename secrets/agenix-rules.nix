let
  keys = import ../lib/keys.nix;
  secrets = [
    "backup.age"
    "smtp.age"
    "vercel.age"
    "vpn.age"
    "zfs.age"
  ];
in
builtins.listToAttrs (
  map (s: {
    name = s;
    value.publicKeys = [ keys.age.nas keys.age.work ] ++ (if s == "smtp.age" then [ keys.age.pi ] else [ ]);
  }) secrets
)
