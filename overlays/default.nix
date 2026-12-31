# This file defines overlays
{ ... }:
{
  # This one brings our custom packages from the 'pkgs' directory
  additions = final: _prev: import ../pkgs { pkgs = final; };

  # This one contains whatever you want to overlay
  # You can change versions, add patches, set compilation flags, anything really.
  # https://nixos.wiki/wiki/Overlays
  modifications = final: prev: {
    # blesh = prev.blesh.overrideAttrs (old: {
    #   # Fix blesh on WSL2+systemd: /run/user/$UID exists and is writable,
    #   # but blesh unconditionally skips it when is-wsl is true.
    #   postPatch = (old.postPatch or "") + ''
    #     sed -i '/\[\[ $runtime_dir == \/run\/user\/\* \]\] && ble\/base\/is-wsl && return 1/d' ble.sh
    #   '';
    #   installPhase = builtins.replaceStrings [ "cp -rv $src/*" ] [ "cp -rv ./*" ] old.installPhase;
    # });
    nautilus = prev.nautilus.overrideAttrs (nsuper: {
      buildInputs =
        nsuper.buildInputs
        ++ (with prev.gst_all_1; [
          gst-plugins-good
          gst-plugins-bad
        ]);
    });
    headscale = prev.headscale.overrideAttrs (_old: rec {
      version = "0.29.8-unstable-2026-12-17";
      src = final.fetchFromGitHub {
        owner = "juanfont";
        repo = "headscale";
        rev = "332a37e824eb9cad1e940143f4ce28b9452d1ee5";
        hash = "sha256-rPcvIRXvpEbKHEhxP9Xv0LRMCuvVMzinDSpT0yr1N7c=";
      };
      vendorHash = "sha256-inCnwnPkvoMtT0TPX4IHOItL6ndio2N+UtZ2Ik2kxtk=";
      postPatch = ''
        substituteInPlace hscontrol/types/version.go \
          --replace-fail 'Version:   "dev"' 'Version:   "${version}"' \
          --replace-fail 'Commit:    "unknown"' 'Commit:    "332a37e824eb9cad1e940143f4ce28b9452d1ee5"'
      '';
    });
    strata-cli = prev.strata-cli.overrideAttrs (old: rec {
      version = "0.2.36";
      src = final.fetchFromGitHub {
        owner = "Niko1221";
        repo = "Strata";
        tag = "v${version}";
        hash = "sha256-pi3KbimIyZuJGnxBF58aJnhQDvUOzg6slxyRT4AvAAI=";
      };
      postPatch = (old.postPatch or "") + ''
        substituteInPlace terminal/tools/image/qimage.py \
          --replace-fail "CMAKE_CXX_COMPILER={llvm / 'bin' / 'clang++'}" \
            "CMAKE_CXX_COMPILER={shutil.which('g++') or llvm / 'bin' / 'clang++'}"
      '';
    });
    niri = prev.niri.overrideAttrs (
      finalAttrs: prevAttrs: {
        src = final.fetchFromGitHub {
          inherit (prevAttrs.src) repo;
          owner = "niri-wm";
          # Track the latest upstream commit.
          rev = "e1d3b0c47ce5bb77f16e5006aba604d23b233649";
          hash = "sha256-DHSudbdHVLNvSN3yhq7u0r68ZONHhWahkL0l30kD0hc=";
        };

        cargoDeps = final.rustPlatform.fetchCargoVendor {
          inherit (finalAttrs) src;
          hash = "sha256-Yqvambc4F7PdGkGxrxp5xD6PqAEAWmMgqOYZRY+TIBA=";
        };
      }
    );
    mitmproxy = prev.mitmproxy.overridePythonAttrs (old: {
      disabledTests = (old.disabledTests or [ ]) ++ [ "test_emudhra" ];
    });
    # rss2email from main branch that support lmtp feature
    rss2email = prev.rss2email.overrideAttrs (old: {
      version = "3.12.2";
      src = prev.pkgs.fetchFromGitHub {
        owner = "rss2email";
        repo = "rss2email";
        rev = "9e985706bb13616d0333cd71eae5b03dc7388af6";
        hash = "sha256-DrTV+RRhhf6bzKSwZMbg1bm6U3SpqDS7lK6yIKOkaZo=";
      };
      patches = null;
      installCheckPhase = null;
      doCheck = false;
      dontUseUnittestCheck = true;
    });
    # pi-ai 1.5 depends on pi-schema, which the nixpkgs package omits when
    # replacing its runtime workspace symlinks. Background subagents need it.
    pi-coding-agent = prev.pi-coding-agent.overrideAttrs (old: {
      postInstall = (old.postInstall or "") + ''
        schemaTarget="$out/lib/node_modules/pi-monorepo/node_modules/@earendil-works/pi-schema"
        rm -rf "$schemaTarget"
        cp -r packages/schema "$schemaTarget"
      '';
    });
    vscode-java-debug = prev.vscode-utils.extensionFromVscodeMarketplace {
      name = "vscode-java-debug";
      publisher = "vscjava";
      version = "0.59.2026072407";
      sha256 = "sha256-jnoxo06T/uiEGOcL2I9YUTZ2rT0m8OghWzFCXLx6isY=";
    };
    vscode-java-test = prev.vscode-utils.extensionFromVscodeMarketplace {
      name = "vscode-java-test";
      publisher = "vscjava";
      version = "0.46.2026072702";
      sha256 = "sha256-S91ZJhPOCTtVoI69jeaJNjvkQsduitxtMI88xrFoh8o=";
    };
  };

  # When applied, the unstable nixpkgs set (declared in the flake inputs) will
  # be accessible through 'pkgs.unstable'
  # unstable-packages = final: _prev: {
  #   unstable = import inputs.nixpkgs-unstable {
  #     system = final.system;
  #     config.allowUnfree = true;
  #     overlays = [modifications];
  #   };
  # };
}
