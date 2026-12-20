{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  llvmPackages,
  runCommand,
  gnumake,
  pkg-config,
  gzip,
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
  # compile through clang.
  runtimePath = lib.makeBinPath [clang lld gnumake pkg-config gzip];
in
  stdenv.mkDerivation {
    inherit pname version;

    src = fetchurl {
      inherit urls hash;
      name = "ship-nightly-${build}.tar.gz";
    };

    # The archive has no top-level directory: the binaries sit at its root.
    sourceRoot = ".";

    # The binaries link only glibc (2.44 or newer, for sinh and cosh).
    nativeBuildInputs = [autoPatchelfHook makeWrapper];

    dontConfigure = true;
    dontBuild = true;
    # Upstream already strips them.
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 -t "$out/bin" ship ship-serve shipc
      runHook postInstall
    '';

    postFixup = ''
      for bin in "$out"/bin/*; do
        wrapProgram "$bin" --prefix PATH : "$out/bin:${runtimePath}"
      done
    '';

    passthru = {inherit build;};

    meta = {
      description = "Ship programming language toolchain (experimental nightly)";
      homepage = "https://ship-lang.dev";
      downloadPage = "https://ship-lang.dev/download/";
      # The archive ships without a license file.
      license = lib.licenses.unfree;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      mainProgram = "ship";
      platforms = ["x86_64-linux"];
    };
  }
