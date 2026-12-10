{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:
rustPlatform.buildRustPackage {
  pname = "gamescope-idle";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "gehhilfe";
    repo = "gamescope-idle";
    rev = "33ef5e49a0a86d9c6fc656b30b7cb5bb4f0fd503";
    hash = "sha256-QZIM151SRNFXDc7aLpO7l1ZYdKtOtHmSyQOm8TSI4RM=";
  };

  cargoHash = "sha256-Cq27B4zZpMarT31Tp+BVGUF478nfgqkevSZPtn0yFZM=";

  meta = {
    description = "Controller-aware idle blanking for Gamescope sessions";
    homepage = "https://github.com/gehhilfe/gamescope-idle";
    license = with lib.licenses; [
      mit
      asl20
    ];
    mainProgram = "gamescope-idle";
    platforms = lib.platforms.linux;
  };
}
