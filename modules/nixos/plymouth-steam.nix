{ outputs, pkgs, ... }:
{
  boot = {
    kernelParams = [
      "quiet"
      "splash"
      "console=/dev/null"
      "plymouth.graphical"
    ];
    plymouth = {
      enable = true;
      theme = "nixos-chase-glitch-steam-mark";
      themePackages = [
        outputs.packages.${pkgs.stdenv.hostPlatform.system}.plymouth-nixos-chase-glitch-mark
      ];
    };
  };
}
