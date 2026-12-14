{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.rex-rune;
  jsonFormat = pkgs.formats.json { };
  settingsFile = jsonFormat.generate "rex-rune-settings.json" cfg.settings;
in
{
  options.programs.rex-rune = {
    enable = lib.mkEnableOption "Rex Rune";

    package = lib.mkPackageOption pkgs "rex-rune" { };

    settings = lib.mkOption {
      inherit (jsonFormat) type;
      default = { };
      example = {
        font_family = "JetBrainsMono Nerd Font";
        font_size = 14;
        pane_density = "comfortable";
      };
      description = ''
        Settings merged into {file}`$XDG_CONFIG_HOME/rex-rune/workspace.json` during
        Home Manager activation. Rex Rune stores mutable host and session state in
        the same file, so this module merges only the declared settings instead of
        replacing or symlinking the whole file. Declared values win on each activation.
        See <https://github.com/shuv1337/rex-rune/blob/v0.19.0/docs/configuration.md>.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    home.activation.rexRunePiIntegration = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [[ -v DRY_RUN ]]; then
        echo "Would install Rex's Pi skill integration"
      else
        ${lib.getExe pkgs.rex} skill setup --agent pi
      fi
    '';

    home.activation.rexRuneSettings = lib.mkIf (cfg.settings != { }) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        configFile="${config.xdg.configHome}/rex-rune/workspace.json"
        if [[ -v DRY_RUN ]]; then
          echo "Would merge Nix-generated Rex Rune settings into $configFile"
        else
          mkdir -p "$(dirname "$configFile")"
          if [ -L "$configFile" ] || { [ -e "$configFile" ] && [ ! -f "$configFile" ]; }; then
            echo "refusing to merge Rex Rune settings into non-regular file: $configFile" >&2
            exit 1
          fi

          tmp="$(mktemp "''${configFile}.XXXXXX")"
          trap 'rm -f "$tmp"' EXIT
          if [ -e "$configFile" ]; then
            if ! ${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$configFile" ${settingsFile} > "$tmp"; then
              echo "failed to merge Rex Rune settings into $configFile" >&2
              exit 1
            fi
          else
            cp ${settingsFile} "$tmp"
          fi
          chmod 600 "$tmp"
          mv -f "$tmp" "$configFile"
          trap - EXIT
        fi
      ''
    );
  };
}
