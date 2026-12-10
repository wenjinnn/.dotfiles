{ outputs, pkgs, ... }:
{
  kernelParams = [
    "quiet"
    "splash"
    "console=/dev/null"
  ];
  boot.plymouth = {
    enable = true;
    theme = "nixos-chase-glitch-steam-mark";
    themePackages = [
      outputs.packages.${pkgs.stdenv.hostPlatform.system}.plymouth-nixos-chase-glitch-mark
    ];
  };
}
