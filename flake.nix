{
  description = "My nix configs.";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    rex.url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
    rex.inputs.nixpkgs.follows = "nixpkgs";
    nix-darwin.url = "github:nix-darwin/nix-darwin";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";
    pi.url = "github:earendil-works/pi/stable";
    pi.inputs.nixpkgs.follows = "nixpkgs";
    # Only used for x86_64-darwin; avoid fetching a second nixpkgs.
    pi.inputs.nixpkgs-darwin-x64.follows = "nixpkgs";
    tangled.url = "git+https://tangled.org/tangled.org/core?ref=refs/tags/cli-v0.1.0&shallow=1";
    tangled.inputs.nixpkgs.follows = "nixpkgs";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
  };

  outputs =
    inputs@{ nixpkgs, ... }:
    let
      user = "alex";
      email = "hello@alexgrover.me";

      platforms = {
        darwin = {
          aarch64-darwin = [
            "personal"
            "work"
          ];
        };

        nixos = {
          aarch64-linux = [ "pi" ];
          x86_64-linux = [ "nas" ];
        };
      };

      mkSystem = import ./lib/mksystem.nix {
        inherit
          nixpkgs
          inputs
          user
          email
          ;
      };
      mkConfigurations = nixpkgs.lib.concatMapAttrs (
        system: hosts: nixpkgs.lib.genAttrs hosts (name: mkSystem { inherit name system; })
      );
    in
    {
      formatter = nixpkgs.lib.genAttrs (builtins.concatMap builtins.attrNames (
        builtins.attrValues platforms
      )) (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);

      darwinConfigurations = mkConfigurations platforms.darwin;
      nixosConfigurations = mkConfigurations platforms.nixos;
    };
}
