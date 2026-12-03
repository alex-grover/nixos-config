# alex-grover/nixos-config

My nix configs.

## Getting Started (Mac)

```sh
# Install nix
curl -L https://nixos.org/nix/install | sh

# Clone repo
sudo mkdir -p /etc/nix-darwin
sudo chown $(id -nu):$(id -ng) /etc/nix-darwin
nix-shell -p jujutsu --run jj git clone --no-colocate https://github.com/alex-grover/nixos-config.git /etc/nix-darwin

# Install nix-darwin and set up system
sudo nix run nix-darwin/nix-darwin-25.11#darwin-rebuild --extra-experimental-features "nix-command flakes" -- switch --flake /etc/nix-darwin#<host>
```

## Set up agenix on a new NixOS host

On the new host, open a shell with the flake's age package (replace `<host>` with the NixOS configuration name):

```sh
nix shell '/etc/nixos#nixosConfigurations.<host>.pkgs.age'
```

Create a unique post-quantum identity on the root filesystem, where it is available before encrypted data volumes are unlocked:

```sh
sudo install -d -o root -g root -m 0700 /var/lib/agenix
sudo "$(command -v age-keygen)" -pq -o /var/lib/agenix/identity.agekey
```

Add the printed public `age1pq1…` recipient to `lib/keys.nix`. The current rules in `secrets/agenix-rules.nix` use all listed recipients for every file; scope those rules before re-encrypting if the new host only needs some secrets. Never commit the private `identity.agekey` or copy it to another host.

On the work Mac, run `agenix -e <file.age> -i ~/.config/age/identity.agekey` from `/etc/nix-darwin/secrets`.

## Usage

```sh
# Rebuild
nh darwin switch

# Update
nh darwin switch --update
```
