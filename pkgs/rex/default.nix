{
  fetchurl,
  fetchzip,
  glibc,
  lib,
  pam,
  patchelf,
  stdenv,
  stdenvNoCC,
}:
let
  sources = {
    "x86_64-linux" = {
      url = "https://blob.superlogical.com/download/rex/stable/fd6318a2a8b1aeb29f554dc25d55aaaa8febbdb0/rex-linux-amd64.tar.gz";
      hash = "sha256-XtvQI+g3uIzDdrVHrAyECAkZMLphy5QeW0KdoeIqGaw=";
    };
    "aarch64-linux" = {
      url = "https://blob.superlogical.com/download/rex/stable/fd6318a2a8b1aeb29f554dc25d55aaaa8febbdb0/rex-linux-arm64.tar.gz";
      hash = "sha256-hmj5qJXEROGMbfgwlOKQzbkgxa58vJLrTT4S/BDQXOo=";
    };
  };
  source = sources.${stdenv.hostPlatform.system};
  rexAssets = fetchzip {
    url = "https://pkgs.superlogical.com/rex/nix/stable/1.0.1.tar.gz";
    hash = "sha256-XsMHbwTwIsvGv53ffvOh1uXjt6u3FiDJWQxrCCQEXO0=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "rex";
  version = "1.0.1";

  src = fetchurl {
    inherit (source) url hash;
  };
  sourceRoot = ".";

  dontStrip = true;
  dontPatchELF = true;
  nativeBuildInputs = [ patchelf ];

  installPhase = ''
    runHook preInstall
    install -Dm755 rex "$out/bin/rex"
    ln -s rex "$out/bin/rex-open"

    for name in x/xterm-rex 78/xterm-rex r/rex 72/rex; do
      install -Dm644 ${rexAssets}/xterm-rex.bin "$out/share/terminfo/$name"
    done
    install -Dm644 ${rexAssets}/50-rex.conf "$out/share/rex/ssh_config.d/50-rex.conf"
    runHook postInstall
  '';

  postInstall = ''
    bin="$out/bin/rex"
    rpath=${lib.getLib glibc}/lib:${lib.getLib pam}/lib
    patchelf --set-rpath "$rpath" "$bin"
    patchelf --set-interpreter "$(cat ${stdenv.cc}/nix-support/dynamic-linker)" "$bin"
  '';

  meta = {
    description = "The multiplexer for all work";
    homepage = "https://superlogical.com";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames sources;
    mainProgram = "rex";
  };
}
