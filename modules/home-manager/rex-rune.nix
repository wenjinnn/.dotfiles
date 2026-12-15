{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.rex-rune;
in
{
  options.programs.rex-rune = {
    enable = lib.mkEnableOption "Rex Rune" // {
      default = true;
    };

    package = lib.mkPackageOption pkgs "rex-rune" { };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    xdg.configFile."rex-rune/workspace.json".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.sessionVariables.DOTFILES}/xdg/config/rex-rune/workspace.json";

    home.activation.rexRunePiIntegration = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [[ -v DRY_RUN ]]; then
        echo "Would install Rex's Pi skill integration"
      else
        ${lib.getExe pkgs.rex} skill setup --agent pi
      fi
    '';
  };
}
