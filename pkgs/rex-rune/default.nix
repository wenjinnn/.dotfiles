{
  fetchurl,
  fontconfig,
  lib,
  libGL,
  libx11,
  libxcursor,
  libxi,
  libxkbcommon,
  libxrandr,
  makeWrapper,
  patchelf,
  stdenv,
  stdenvNoCC,
  vulkan-loader,
  wayland,
}:
let
  version = "0.23.1";
  sources = {
    "x86_64-linux" = {
      arch = "x86_64";
      hash = "sha256-qLi+/YwDNOFLFScAG4VRKQ4SZ/NTApRBKk8tmPp7DDw=";
    };
    "aarch64-linux" = {
      arch = "aarch64";
      hash = "sha256-04S/EL1Vngres9tg/w4Nn3xQh0o0WYMnPe8SNcZ85hY=";
    };
  };
  source = sources.${stdenv.hostPlatform.system};
  runtimeLibraries = [
    fontconfig
    libxkbcommon
    wayland
    libGL
    vulkan-loader
    libx11
    libxcursor
    libxi
    libxrandr
  ];
in
stdenvNoCC.mkDerivation {
  pname = "rex-rune";
  inherit version;

  src = fetchurl {
    url = "https://github.com/shuv1337/rex-rune/releases/download/v${version}/rex-rune-${version}-${source.arch}-linux-gnu.tar.gz";
    inherit (source) hash;
  };
  sourceRoot = "rex-rune-${version}-${source.arch}-linux-gnu";
  dontConfigure = true;
  dontBuild = true;
  dontPatchELF = true;
  dontStrip = true;
  nativeBuildInputs = [
    makeWrapper
    patchelf
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/rex-rune "$out/bin/rex-rune"
    install -Dm644 LICENSE "$out/share/licenses/rex-rune/LICENSE"
    cp -R licenses "$out/share/licenses/rex-rune/"

    install -Dm644 resources/dev.shuv.rex-rune.desktop \
      "$out/share/applications/dev.shuv.rex-rune.desktop"
    substituteInPlace "$out/share/applications/dev.shuv.rex-rune.desktop" \
      --replace-fail 'Exec=rex-rune' "Exec=$out/bin/rex-rune"
    for size in 32 128 256; do
      install -Dm644 "resources/icons/''${size}x''${size}/apps/dev.shuv.rex-rune.png" \
        "$out/share/icons/hicolor/''${size}x''${size}/apps/dev.shuv.rex-rune.png"
    done
    runHook postInstall
  '';

  postInstall = ''
    bin="$out/bin/rex-rune"
    rpath=${
      lib.makeLibraryPath (
        runtimeLibraries
        ++ [
          stdenv.cc.cc.lib
          stdenv.cc.libc
        ]
      )
    }
    patchelf --set-rpath "$rpath" "$bin"
    patchelf --set-interpreter "$(cat ${stdenv.cc}/nix-support/dynamic-linker)" "$bin"

    wrapProgram "$bin" \
      --run 'if [ -d /mnt/wslg ]; then
        export INPUT_METHOD=fcitx GTK_IM_MODULE=fcitx QT_IM_MODULE=fcitx XMODIFIERS=@im=fcitx
        export SDL_IM_MODULE=fcitx GLFW_IM_MODULE=ibus
        export DISPLAY="''${DISPLAY:-:0}"
        unset WAYLAND_DISPLAY
      fi' \
      --set REX_RUNE_CHANNEL nix \
      --prefix PATH : ${lib.makeBinPath [ fontconfig ]} \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibraries}
    ln -s rex-rune "$out/bin/rex-linux"
  '';

  passthru = { inherit runtimeLibraries; };

  meta = {
    description = "Native Linux Rune client for existing Rex terminal servers";
    homepage = "https://github.com/shuv1337/rex-rune";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames sources;
    mainProgram = "rex-rune";
  };
}
