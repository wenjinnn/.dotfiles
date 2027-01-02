{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}:
{
  imports = with outputs.homeManagerModules; [
    # If you want to use modules your own flake exports (from modules/home-manager):
    # outputs.homeManagerModules.example
    de
    mpv
    ghostty
  ];

  # nixpkgs.config.permittedInsecurePackages = [
  #   "openssl-1.1.1w"
  # ];

  gtk.gtk3.bookmarks =
    let
      homePath = "file://${config.home.homeDirectory}";
    in
    [
      "${homePath}/Documents"
      "${homePath}/Downloads"
      "${homePath}/Music"
      "${homePath}/Pictures"
      "${homePath}/Public"
      "${homePath}/Repo"
      "${homePath}/Templates"
      "${homePath}/Videos"
    ];

  services.remmina.enable = true;
  services.jellyfin-mpv-shim.enable = true;
  systemd.user.services.jellyfin-mpv-shim.Service.Environment = [
    "JELLYFIN_MPV_SHIM_UI_FONT=${pkgs.sarasa-gothic}/share/fonts/truetype/Sarasa-Regular.ttc"
  ];
  systemd.user.services.rex.Service.Environment = [ "WAYLAND_DISPLAY=wayland-0" ];

  programs = {
    obs-studio = {
      enable = true;
      plugins = with pkgs.obs-studio-plugins; [
        wlrobs
        input-overlay
      ];
    };
    obsidian = {
      enable = true;
      cli.enable = true;
    };
  };

  home.packages = with pkgs; [
    gimp3-with-plugins
    wayscriber
    darktable
    scrcpy
    wireshark
    mitmproxy
    waydroid
    telegram-desktop
    discord
    dbx
    wechat
    shotcut
    qq
    wemeet
    wpsoffice-cn
    jellyfin-mpv-shim
    inputs.winapps.packages.${pkgs.stdenv.hostPlatform.system}.winapps
    inputs.winapps.packages.${pkgs.stdenv.hostPlatform.system}.winapps-launcher
    # nur.repos.xddxdd.dingtalk
  ];
}
