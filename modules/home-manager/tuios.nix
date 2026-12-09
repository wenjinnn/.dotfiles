{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.tuios;
  tomlFormat = pkgs.formats.toml { };
in
{
  options.programs.tuios = {
    enable = lib.mkEnableOption "TUIOS terminal window manager";

    package = lib.mkPackageOption pkgs "tuios" { nullable = true; };

    settings = lib.mkOption {
      inherit (tomlFormat) type;
      default = { };
      example = {
        appearance.theme = "catppuccin_mocha";
        keybindings.preset = "tmux";
        startup.tiled = true;
      };
      description = ''
        Settings written to
        {file}`$XDG_CONFIG_HOME/tuios/config.d/10-home-manager.toml`.
        TUIOS reads drop-ins before `config.toml`, which remains unmanaged so
        interactive changes can be saved without writing to the Nix store.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = lib.mkIf (cfg.package != null) [ cfg.package ];

    home.file."${config.xdg.configHome}/tuios/config.d/10-home-manager.toml" =
      lib.mkIf (cfg.settings != { })
        {
          source = tomlFormat.generate "tuios-defaults.toml" cfg.settings;
        };
  };
}
