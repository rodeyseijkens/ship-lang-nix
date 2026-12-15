{
  description = "Ship - an experimental self-hosted programming language (nightly)";

  # Prebuilt binaries from CI. Nix applies these only for trusted users, and
  # asks first unless run with --accept-flake-config.
  nixConfig = {
    extra-substituters = ["https://ship-lang-nix.cachix.org"];
    extra-trusted-public-keys = ["ship-lang-nix.cachix.org-1:j/+fPzBdS+Vgd1aP6COlb3ncjWZGNRpC0tEOSbBG0BU="];
  };

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = {
    self,
    nixpkgs,
  }: let
    system = "x86_64-linux";
    pkgs = import nixpkgs {
      inherit system;
      config.allowUnfree = true;
    };
    versions = import ./versions.nix;
    mkShip = callPackage:
      callPackage ./package.nix {
        inherit (versions.nightly) version build hash urls;
      };
    ship = mkShip pkgs.callPackage;
  in {
    packages.${system} = {
      default = ship;
      inherit ship;
      ship-nightly = ship;
    };

    apps.${system} = let
      app = name: {
        type = "app";
        program = "${ship}/bin/${name}";
        meta.description = "Run ${name} from the Ship nightly";
      };
    in {
      default = app "ship";
      ship = app "ship";
      shipc = app "shipc";
      ship-serve = app "ship-serve";
      ship-studio = app "ship-studio";
      ship-lsp = app "ship-lsp";
    };

    overlays.default = final: prev: {
      ship-lang = mkShip final.callPackage;
    };

    nixosModules.default = {...}: {
      environment.systemPackages = [self.packages.${system}.ship];
    };

    homeManagerModules.default = {...}: {
      home.packages = [self.packages.${system}.ship];
    };

    formatter.${system} = pkgs.alejandra;
  };
}
