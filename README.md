# Ship for NixOS

Unofficial Nix package for [Ship](https://ship-lang.dev), an experimental
self-hosted programming language.

> **Upstream warning:** Ship is an experimental nightly. Syntax, stdlib, tooling
> and binary formats can change without notice. Don't use it for anything real.

Ship ships as a source snapshot only. This flake builds it from the pinned LLVM
seed (`seed.ll.gz` → stage0 → stage1 → `shipc` → tools) with clang. That
takes about 5–10 minutes, so CI pushes each build to a
[binary cache](#binary-cache).

## Binary cache

The Auto Update workflow pushes every build to `ship-lang-nix.cachix.org`. With
the cache enabled, Nix downloads Ship instead of compiling it.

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
`inputs.nixpkgs.follows = "nixpkgs"` or the overlay, Ship builds against your
nixpkgs, gets a different store path, and compiles locally.

## Direct Run (no install)

```bash
nix run github:rodeyseijkens/ship-lang-nix --impure -- --help
nix run github:rodeyseijkens/ship-lang-nix --impure -- new demo
```

Other tools are exposed as apps:

```bash
nix run github:rodeyseijkens/ship-lang-nix#ship-studio --impure
nix run github:rodeyseijkens/ship-lang-nix#ship-lsp --impure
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

The package is marked `unfree` because the source snapshot has no license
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
| `ship-studio` | Studio workbench (`ship studio web`)                   |
| `ship-lsp`    | Language server (`ship lsp`)                           |
| `ship-tui`    | Terminal UI (`ship tui`)                               |

Each binary is wrapped with clang, lld, make, pkg-config and gzip on `PATH`,
because `ship build`/`exec`/`test` compile through clang at runtime.

Headers live in `$out/lib/ship`, and the vendored C sources and agent skills
live in `$out/share/ship`.

## Packaging notes

- Upstream's install instructions extract with `--strip-components=1`, but the
  archive has no top-level folder, so that mangles the tree. This package
  extracts it as-is.
- The bootstrap runs its driver under `env -i PATH=$(TOOLS)`, defaulting to
  `/usr/bin:/bin`. The build passes the sandbox `PATH` instead.
- `ship-studio`, `ship-lsp` and `ship-tui` are best-effort. If a nightly can't
  compile one of them (build `e68181e8…` shipped a broken `tools/tui/tui.sexp`),
  the package leaves that tool out instead of failing to build.
- `ship-serve` puts its socket in `/tmp` and refuses directories that aren't
  owned by root or the current user.

## Updates

Upstream serves a single mutable `ship-nightly.tar.gz`. A GitHub Action runs
`./update.sh` every 6 hours. It reads `https://ship-lang.dev/releases.json`,
checks the tarball's sha256 against the manifest, pins it in `versions.nix`,
test-builds, and mirrors the tarball as a `nightly-<build>` release asset. The
package fetches from that mirror first, so an older pin still builds after
upstream has moved on.

```bash
./update.sh          # update to the latest nightly
FORCE=1 ./update.sh  # re-pin even if the build id hasn't changed
```

## License

The Nix packaging is MIT. Ship's source snapshot ships without a license.

## Links

- [Ship](https://ship-lang.dev)
- [Download page](https://ship-lang.dev/download/)
