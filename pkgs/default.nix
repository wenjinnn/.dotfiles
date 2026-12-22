# Custom packages, that can be defined similarly to ones from nixpkgs
# You can build them using 'nix build .#example'
{ pkgs, ... }:
{
  rex = pkgs.callPackage ./rex { };
  rex-rune = pkgs.callPackage ./rex-rune { };

  # example = pkgs.callPackage ./example { };
  wallpaper-get = pkgs.callPackage ./wallpaper-get { };
  wallpaper-switch = pkgs.callPackage ./wallpaper-switch { };
  fhs = pkgs.callPackage ./fhs { };
  qmd = pkgs.callPackage ./qmd { };
  dbx = pkgs.callPackage ./dbx { };
  oh-my-pi = pkgs.callPackage ./oh-my-pi/package.nix { };
  pi-piper-tts-mcp = pkgs.callPackage ./pi-piper-tts-mcp { };
  # jdtls wrapper for pi-lens: no metadata files at project root + shared nvim cache dirs
  jdtls-pi-lens = pkgs.callPackage ./jdtls-pi-lens { };
  reef-roll-filter-ble-gateway = pkgs.callPackage ./reef-roll-filter-ble-gateway { };
  plymouth-nixos-chase = pkgs.callPackage ./plymouth-nixos-chase/package.nix { };
  plymouth-nixos-chase-glitch-mark = pkgs.callPackage ./plymouth-nixos-chase/package.nix {
    settings.glitch = 1;
  };
}
