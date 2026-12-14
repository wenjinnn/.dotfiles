{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  me,
  ...
}:
{
  imports = with outputs.homeManagerModules; [
    # If you want to use modules your own flake exports (from modules/home-manager):
    # outputs.homeManagerModules.example
    de
    fcitx5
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

  programs = {
    rex-rune = {
      enable = true;
      settings = builtins.fromJSON (builtins.readFile ../../xdg/config/rex-rune/workspace.json);
    };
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
    inputs.winapps.packages.${pkgs.stdenv.hostPlatform.system}.winapps
    inputs.winapps.packages.${pkgs.stdenv.hostPlatform.system}.winapps-launcher
    # nur.repos.xddxdd.dingtalk
  ];
}
