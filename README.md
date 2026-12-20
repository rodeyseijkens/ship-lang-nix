# Ship for NixOS

Unofficial Nix package for [Ship](https://ship-lang.dev), an experimental
self-hosted programming language.

> **Upstream warning:** Ship is an experimental nightly. Syntax, stdlib, tooling
> and binary formats can change without notice. Don't use it for anything real.

Since 2026-12-20, upstream publishes prebuilt Linux x86-64 binaries instead of a
source snapshot. This flake patches those binaries to run on NixOS and wraps them
with the toolchain they need. CI pushes each result to a
[binary cache](#binary-cache).

## Binary cache

The Auto Update workflow pushes every build to `ship-lang-nix.cachix.org`. With
the cache enabled, Nix downloads the finished package instead of patching the
binaries locally.

The flake lists the cache in its `nixConfig`, but Nix only applies that for
trusted users, so enable it yourself. On NixOS:

```nix
nix.settings = {
  substituters = [ "https://ship-lang-nix.cachix.org" ];
  trusted-public-keys = [ "ship-lang-nix.cachix.org-1:j/+fPzBdS+Vgd1aP6COlb3ncjWZGNRpC0tEOSbBG0BU=" ];
};
```

Elsewhere, add the same two settings to `/etc/nix/nix.conf` (as
`extra-substituters` and `extra-trusted-public-keys`), or pass
`--accept-flake-config` if your user is in `trusted-users`.

The cache holds builds made against this flake's pinned nixpkgs. With
`inputs.nixpkgs.follows = "nixpkgs"` or the overlay, Ship is packaged against your
nixpkgs and gets a different store path, so Nix patches it locally. That nixpkgs
needs glibc 2.44 or newer.

## Direct Run (no install)

```bash
nix run github:rodeyseijkens/ship-lang-nix --impure -- --help
nix run github:rodeyseijkens/ship-lang-nix --impure -- new demo
```

The compiler and the daemon are exposed as apps too:

```bash
nix run github:rodeyseijkens/ship-lang-nix#shipc --impure -- --help
nix run github:rodeyseijkens/ship-lang-nix#ship-serve --impure -- --help
```

## Installation

### NixOS

```nix
{
  inputs = {
    # No nixpkgs.follows here: the binary cache only matches the flake's own pin.
    ship.url = "github:rodeyseijkens/ship-lang-nix";
  };

  outputs = { self, nixpkgs, ship, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      modules = [
        ship.nixosModules.default
        # ... your other modules
      ];
    };
  };
}
```

### Home Manager

```nix
{
  home.packages = [
    ship.packages.x86_64-linux.ship
  ];
}
```

or import `ship.homeManagerModules.default`.

### Overlay

```nix
{
  nixpkgs.overlays = [ ship.overlays.default ];
  environment.systemPackages = [ pkgs.ship-lang ];
}
```

The package is marked `unfree` because the upstream archive has no license
file, so overlay users need `nixpkgs.config.allowUnfree = true` (or an
`allowUnfreePredicate` for `ship`). The flake's own `packages` output
already allows it.

### Imperative Install

```bash
nix profile install github:rodeyseijkens/ship-lang-nix --impure
```

## What you get

| Binary        | Notes                                                  |
| ------------- | ------------------------------------------------------ |
| `ship`        | CLI: `new`, `build`, `check`, `test`, `exec`, `tool`…   |
| `shipc`       | Compiler                                               |
| `ship-serve`  | Compile daemon that `ship` starts on demand            |

Each binary is wrapped with clang, lld, make, pkg-config and gzip on `PATH`,
because `ship build`/`exec`/`test` compile through clang at runtime.

The upstream archive holds only these three binaries. It leaves out
`ship-studio`, `ship-lsp`, `ship-tui`, the vendored C sources and the offline
book, so `ship studio`, `ship lsp`, `ship tui` and `ship book` fail. To keep
studio, lsp and tui, pin the last source build packaged here. It may no longer be
in the binary cache, and then it compiles locally in about 5–10 minutes:

```nix
ship.url = "github:rodeyseijkens/ship-lang-nix/nightly-c22fa7bb3bd2043d531ec18d87b5b1bd";
```

## Packaging notes

- The archive has no top-level folder, so this package extracts it as-is.
- The binaries expect `/lib64/ld-linux-x86-64.so.2`, which NixOS doesn't have.
  `autoPatchelfHook` points them at the glibc from nixpkgs.
- `ship-serve` puts its socket under `$XDG_RUNTIME_DIR/ship`. Set
  `SHIP_SERVE_SOCK` to override the path.

## Updates

Upstream replaces its nightly with every build. A GitHub Action runs
`./update.sh` every 6 hours. It reads `https://ship-lang.dev/releases.json`,
downloads the `linux-amd64` archive listed there, checks its sha256, pins it in
`versions.nix`, test-builds, and mirrors the archive as a `nightly-<build>`
release asset. The package fetches from that mirror first, so an older pin still
builds after upstream has moved on.

```bash
./update.sh          # update to the latest nightly
FORCE=1 ./update.sh  # re-pin even if the build id hasn't changed
```

## License

The Nix packaging is MIT. Ship's archive comes without a license.

## Links

- [Ship](https://ship-lang.dev)
- [Download page](https://ship-lang.dev/download/)
