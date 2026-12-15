{
  lib,
  stdenv,
  fetchurl,
  llvmPackages,
  runCommand,
  gnumake,
  pkg-config,
  gzip,
  util-linux,
  sqlite,
  makeWrapper,
  pname ? "ship",
  version,
  build,
  hash,
  urls,
}: let
  # Ship feeds LLVM IR (-x ir) to clang. The Nix cc-wrapper adds C/C++ include
  # flags to every call, which clang reports as unused on each compile, so tell
  # it to keep quiet about those.
  clang = runCommand "ship-clang" {nativeBuildInputs = [makeWrapper];} ''
    mkdir -p $out/bin
    for tool in clang clang++ cc c++; do
      makeWrapper ${llvmPackages.clang}/bin/$tool $out/bin/$tool \
        --add-flags -Qunused-arguments
    done
  '';
  lld = llvmPackages.bintools;

  # Tools Ship calls at runtime: `ship build`, `ship exec` and `ship test`
  # compile through clang, the same toolchain the bootstrap uses.
  runtimePath = lib.makeBinPath [clang lld gnumake pkg-config gzip];
in
  stdenv.mkDerivation {
    inherit pname version;

    src = fetchurl {
      inherit urls hash;
      name = "ship-nightly-${build}.tar.gz";
    };

    # The archive has no top-level directory: bootstrap/, std/, libs/, apps/,
    # tools/ and workspace.sexp sit at its root. (Upstream's own instructions
    # pass --strip-components=1, which mangles that layout.)
    sourceRoot = ".";
    unpackPhase = ''
      runHook preUnpack
      tar -xzf "$src"
      runHook postUnpack
    '';

    # util-linux provides flock, which the bootstrap Makefile uses to serialize
    # driver runs and seed generation.
    nativeBuildInputs = [clang gnumake pkg-config gzip util-linux makeWrapper];
    buildInputs = [sqlite];

    # The bootstrap Makefile runs its driver under `env -i PATH=$(TOOLS)` with
    # TOOLS defaulting to clang's directory plus /usr/bin:/bin. Neither of those
    # holds the rest of the toolchain inside the Nix sandbox, so hand it PATH.
    makeFlags = [
      "CLANG=clang"
      "OUT=$(NIX_BUILD_TOP)/ship-out"
    ];

    dontConfigure = true;
    enableParallelBuilding = false;

    buildPhase = ''
      runHook preBuild

      export HOME="$NIX_BUILD_TOP/home"
      mkdir -p "$HOME"
      out_dir="$NIX_BUILD_TOP/ship-out"

      make $makeFlags TOOLS="$PATH" all

      # Mirror the Makefile's human-tools target, one tool at a time, so a tool
      # that the current nightly cannot compile is skipped instead of failing
      # the whole package.
      # The package name must come last: anything after it is passed to the tool.
      build_tool() {
        local name="$1" pkg="$2"; shift 2
        echo "[ship-nix] Building $name..."
        if SHIP_BIN="$out_dir/ship" SHIP_SERVE_BIN="$out_dir/ship-serve" \
          "$out_dir/ship" "$@" -o "$out_dir/$name.tmp" "$pkg"; then
          mv "$out_dir/$name.tmp" "$out_dir/$name"
        else
          rm -f "$out_dir/$name.tmp"
          echo "[ship-nix] warning: $name failed to build in this nightly, skipping" >&2
        fi
      }
      build_tool ship-studio studio build --workspace "$PWD" --program studio
      build_tool ship-lsp lsp tool --workspace "$PWD" --build
      build_tool ship-tui tui tool --workspace "$PWD" --build

      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall

      out_dir="$NIX_BUILD_TOP/ship-out"

      make $makeFlags TOOLS="$PATH" SKIP_BUILD=1 PREFIX="$out" install-core

      for tool in ship-studio ship-lsp ship-tui; do
        if [ -x "$out_dir/$tool" ]; then
          install -Dm755 "$out_dir/$tool" "$out/bin/$tool"
        fi
      done

      runHook postInstall
    '';

    postFixup = ''
      for bin in "$out"/bin/*; do
        wrapProgram "$bin" \
          --prefix PATH : "$out/bin:${runtimePath}" \
          --set-default SHIP_STD_HEADERS "$out/lib/ship/ship-std.headers"
      done
    '';

    passthru = {inherit build;};

    meta = {
      description = "Ship programming language toolchain (experimental nightly)";
      homepage = "https://ship-lang.dev";
      downloadPage = "https://ship-lang.dev/download/";
      # The source snapshot ships without a license file.
      license = lib.licenses.unfree;
      mainProgram = "ship";
      platforms = ["x86_64-linux"];
    };
  }
