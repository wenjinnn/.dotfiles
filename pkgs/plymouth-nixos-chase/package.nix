{
  lib,
  stdenvNoCC,
  fetchurl,
  python3,
  resvg,
  optipng,
  ffmpeg-headless,
  settings ? { },
}:
let
  inherit
    (lib.recursiveUpdate {
      steps = 16;
      ticks = 1;
      trail = 2;
      dim = 0.3;
      height = 400;
      glitch = 0;
    } settings)
    steps
    ticks
    trail
    dim
    height
    glitch
    ;
  name = "nixos-chase" + lib.optionalString (glitch > 0) "-glitch" + "-steam-mark";
  logo = fetchurl {
    url = "https://github.com/NixOS/branding/releases/download/nixos-branding-guide-v0.2.0/nixos-logo-default-gradient-white-regular-vertical-minimal.svg";
    hash = "sha256-jHlVDGJtVs+VcyXvoT6XKiuFO6TdKu5y4VFXAkHfCWs=";
  };
  python = python3.withPackages (ps: [ ps.pillow ]);

  colours = ''
    logo_file=${logo}
    background_hex=000000 background="0, 0, 0" text="1, 1, 1"
    label="0.7, 0.7, 0.7" error="1, 0.2, 0.2" message="1, 0.75, 0.2"
  '';

  makeFrames =
    {
      steps,
      height,
    }:
    ''
      python3 -I ${./logo-chase.py} "$logo_file" frames ${toString steps} ${toString trail} ${toString dim}
      for f in frames/*.svg; do
        resvg --height ${toString height} "$f" "''${f%.svg}.png"
      done
      rm frames/*.svg
      logo_height=${toString height}
      steam_height=$((logo_height * 65 / 100))
      steam_gap=$((steam_height / 3))
      resvg --height "$steam_height" ${./steam.svg} steam.png
      python3 -I ${./compose.py} frames steam.png "$steam_gap"
      rm steam.png
    '';

  prepareFrames =
    {
      introFrames,
      loopCount,
    }:
    ''
      mkdir clean-frames sequence
      cp frames/frame-*.png clean-frames/
      clean_frames=(clean-frames/frame-*.png)
      clean_frame_count=''${#clean_frames[@]}
      i=1
      frame=1
      while [ "$i" -le ${toString introFrames} ]; do
        cp "clean-frames/frame-$frame.png" "sequence/frame-$i.png"
        i=$((i + 1))
        frame=$((frame + 1))
        if [ "$frame" -gt "$clean_frame_count" ]; then frame=1; fi
      done
      cycle=0
      while [ "$cycle" -lt ${toString loopCount} ]; do
        frame_in_cycle=0
        while [ "$frame_in_cycle" -lt "$clean_frame_count" ]; do
          cp "clean-frames/frame-$frame.png" "sequence/frame-$i.png"
          i=$((i + 1))
          frame_in_cycle=$((frame_in_cycle + 1))
          frame=$((frame + 1))
          if [ "$frame" -gt "$clean_frame_count" ]; then frame=1; fi
        done
        cycle=$((cycle + 1))
      done
      rm -rf clean-frames frames
      ${
        if glitch > 0 then
          "python3 -I ${./logo-glitch.py} sequence frames ${toString introFrames} \"$clean_frame_count\""
        else
          "mv sequence frames"
      }
      rm -rf sequence
    '';

  videos = stdenvNoCC.mkDerivation {
    pname = "${name}-videos";
    version = "1.0";
    src = logo;
    dontUnpack = true;
    nativeBuildInputs = [
      python
      resvg
      ffmpeg-headless
    ];
    buildPhase = ''
      ${colours}
      render() {
        rm -rf frames
        ${makeFrames {
          steps = 16;
          height = "$1";
        }}
        ${prepareFrames {
          introFrames = 250;
          loopCount = 3;
        }}
        if [ "$4" = lossless ]; then
          codec=(-c:v libvpx-vp9 -lossless 1 -row-mt 1); pixfmt=yuv444p
        elif [[ "$5" == *.webm ]]; then
          codec=(-c:v libvpx-vp9 -crf "$4" -b:v 0 -row-mt 1); pixfmt=yuv420p
        else
          codec=(-c:v libx264 -crf "$4" -preset slow -movflags +faststart); pixfmt=yuv420p
        fi
        ffmpeg -loglevel error -framerate 50 -i frames/frame-%d.png \
          -f lavfi -i "color=0x$background_hex:s=$2x$3:r=50" \
          -filter_complex "[1][0]overlay=(W-w)/2:(H-h)/2:shortest=1,format=$pixfmt" \
          -an "''${codec[@]}" "$5"
      }
      mkdir -p "$out"
      render 800 3840 2160 16 "$out/${name}-4k.mp4"
      render 400 1920 1080 14 "$out/${name}-1080p.mp4"
      render 400 1920 1080 lossless "$out/${name}-1080p-lossless.webm"
      render 300 1280 800 18 "$out/${name}-steamdeck.webm"
    '';
    dontInstall = true;
  };
in
stdenvNoCC.mkDerivation {
  pname = "plymouth-theme-${name}";
  version = "1.0";
  src = logo;
  dontUnpack = true;
  nativeBuildInputs = [
    python
    resvg
    optipng
  ];

  buildPhase = ''
    ${colours}
    ${makeFrames { inherit steps height; }}
    ${prepareFrames {
      introFrames = 250;
      loopCount = 1;
    }}
    optipng -quiet -o1 frames/*.png
  '';

  installPhase = ''
    themedir=$out/share/plymouth/themes/${name}
    mkdir -p "$themedir"
    cp frames/frame-*.png "$themedir/"
    frame_count=$(ls frames/*.png | wc -l)
    intro_frame_count=250

    sed -e "s/FRAME_COUNT_PLACEHOLDER/$frame_count/" \
        -e "s/INTRO_COUNT_PLACEHOLDER/$intro_frame_count/" \
        -e "s/TICKS_PER_FRAME_PLACEHOLDER/${toString ticks}/" \
        -e "s/BACKGROUND_PLACEHOLDER/$background/" \
        -e "s/TEXT_PLACEHOLDER/$text/" \
        -e "s/LABEL_PLACEHOLDER/$label/" \
        -e "s/ERROR_PLACEHOLDER/$error/" \
        -e "s/MESSAGE_PLACEHOLDER/$message/" \
        ${./nixos-chase.script} > "$themedir/${name}.script"

    cat > "$themedir/${name}.plymouth" <<EOF
    [Plymouth Theme]
    Name=${name}
    Description=NixOS and Steam logos with a chasing light
    ModuleName=script

    [script]
    ImageDir=$themedir
    ScriptFile=$themedir/${name}.script
    EOF

    install -Dm644 ${./LICENSE-MIT} $out/share/doc/${name}/LICENSE-MIT
  '';

  passthru = { inherit videos; };

  meta = {
    description = "Plymouth NixOS chase animation with a Steam logo";
    homepage = "https://github.com/DanielTallon/nix-packages/tree/main/plymouth-nixos-chase";
    # NixOS artwork is CC BY 4.0; Steam SVG was supplied by the user.
    license = with lib.licenses; [
      mit
      cc-by-40
    ];
    platforms = lib.platforms.linux;
  };
}
