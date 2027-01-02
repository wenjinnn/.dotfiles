{
  config,
  hostName ? null,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    mkIf
    mkMerge
    mkOption
    types
    ;

  cfg = config.programs.rex-rune;
  rexPackage = inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.rex;
  jsonFormat = pkgs.formats.json { };
  settingsFile = jsonFormat.generate "rex-rune-workspace" cfg.userSettings;
  settingsPath = "${config.xdg.configHome}/rex-rune/workspace.json";
  settingsActivation = ''
    target=${lib.escapeShellArg settingsPath}
    jq=${lib.escapeShellArg (lib.getExe pkgs.jq)}
    directory="$(dirname -- "$target")"
    mkdir -p "$directory"

    # Detach the previous out-of-store symlink before modifying mutable settings.
    if [ -L "$target" ]; then
      tmp="$(mktemp "$directory/.workspace.json.XXXXXX")"
      if [ -e "$target" ]; then
        cat "$target" > "$tmp"
      else
        printf '{}\n' > "$tmp"
      fi
      chmod 600 "$tmp"
      mv -fT "$tmp" "$target"
    fi

    if [ ! -e "$target" ]; then
      printf '{}\n' > "$target"
    fi

    dynamic="$("$jq" -c 'if type == "object" then . else error("workspace settings must be an object") end' "$target")"
    static="$(cat ${lib.escapeShellArg settingsFile})"
    merged="$("$jq" -n --argjson dynamic "$dynamic" --argjson static "$static" '
      def deepmerge(left; right):
        if (left | type) == "object" and (right | type) == "object" then
          reduce (right | keys_unsorted[]) as $key
            (left; .[$key] = deepmerge(.[$key]; right[$key]))
        else
          right
        end;
      deepmerge($dynamic; $static)
    ')"
    tmp="$(mktemp "$directory/.workspace.json.XXXXXX")"
    printf '%s\n' "$merged" > "$tmp"
    chmod 600 "$tmp"
    mv -fT "$tmp" "$target"
  '';
in
{
  options.programs.rex-rune = {
    enable = lib.mkEnableOption "Rex Rune" // {
      default = true;
    };

    package = lib.mkPackageOption pkgs "rex-rune" { };

    mutableUserSettings = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether Rex Rune can update its workspace.json. Existing program-managed
        settings are preserved and merged with the Nix-managed settings on activation.
      '';
    };

    userSettings = mkOption {
      inherit (jsonFormat) type;
      default = {
        chrome_theme = "ghostty:Gruvbox Dark Hard";
        dark_chrome_theme = "ghostty:Gruvbox Dark Hard";
        hosts =
          map
            (host: {
              collapsed = false;
              endpoint =
                if hostName == host.name then "unix://${config.xdg.stateHome}/rex/rune.sock" else host.endpoint;
              label = host.name;
              remote_control = true;
            })
            [
              {
                name = "nixos";
                endpoint = "ssh://${config.home.username}@nixos${config.xdg.stateHome}/rex/rune.sock";
              }
              {
                name = "nixos-rpi5";
                endpoint = "ssh://${config.home.username}@nixos-rpi5${config.xdg.stateHome}/rex/rune.sock";
              }
              {
                name = "nixos-wsl";
                endpoint = "ssh://${config.home.username}@nixos-wsl:2222${config.xdg.stateHome}/rex/rune.sock";
              }
              {
                name = "nixos-minidesk";
                endpoint = "ssh://${config.home.username}@nixos-minidesk${config.xdg.stateHome}/rex/rune.sock";
              }
            ];
        interface.pane_padding_vertical = 3.0;
        pane_density = "compact";
        recorded_shortcuts = [
          {
            action = "client.tab.next";
            keys = [ "ctrl+pagedown" ];
            remove = true;
          }
          {
            action = "client.tab.previous";
            keys = [ "ctrl+pageup" ];
            remove = true;
          }
          {
            action = "pane.split";
            args.direction = "right";
            keys = [ "ctrl+shift+d" ];
            remove = true;
          }
          {
            action = "pane.split";
            args.direction = "right";
            keys = [ "ctrl+shift+\\" ];
          }
          {
            action = "pane.split";
            args.direction = "down";
            keys = [ "ctrl+alt+d" ];
            remove = true;
          }
          {
            action = "pane.split";
            args.direction = "down";
            keys = [ "ctrl+shift+-" ];
          }
          {
            action = "pane.focus";
            args.direction = "right";
            keys = [ "ctrl+alt+right" ];
            remove = true;
          }
          {
            action = "pane.focus";
            args.direction = "up";
            keys = [ "ctrl+alt+up" ];
            remove = true;
          }
          {
            action = "pane.focus";
            args.direction = "down";
            keys = [ "ctrl+alt+down" ];
            remove = true;
          }
          {
            action = "pane.focus";
            args.direction = "left";
            keys = [ "ctrl+alt+left" ];
            remove = true;
          }
          {
            action = "pane.scroll";
            args.lines = -20;
            keys = [ "shift+pageup" ];
            remove = true;
          }
          {
            action = "pane.scroll";
            args.lines = -20;
            keys = [ "ctrl+alt+u" ];
          }
          {
            action = "pane.scroll";
            args.lines = 20;
            keys = [ "shift+pagedown" ];
            remove = true;
          }
          {
            action = "pane.scroll";
            args.lines = 20;
            keys = [ "ctrl+alt+d" ];
          }
          {
            action = "pane.focus";
            args.direction = "left";
            keys = [ "ctrl+shift+h" ];
          }
          {
            action = "pane.focus";
            args.direction = "right";
            keys = [ "ctrl+shift+l" ];
          }
          {
            action = "pane.focus";
            args.direction = "up";
            keys = [ "ctrl+shift+k" ];
          }
          {
            action = "pane.focus";
            args.direction = "down";
            keys = [ "ctrl+shift+j" ];
          }
        ];
        font_fallbacks = [ "Sarasa Mono SC" ];
        terminal.font.line_height = -20;
        terminal_theme = "follow_chrome";
      };
      description = ''
        Nix-managed fields merged into Rex Rune's workspace.json. Nix values take
        precedence over existing values for the same fields.
      '';
    };
  };

  config = mkIf cfg.enable {
    home.packages = [ cfg.package ];

    home.activation = mkMerge [
      (mkIf (cfg.mutableUserSettings && cfg.userSettings != { }) {
        rexRuneUserSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] settingsActivation;
      })
      {
        rexRunePiIntegration = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          if [[ -v DRY_RUN ]]; then
            echo "Would install Rex's Pi skill integration"
          else
            ${lib.getExe rexPackage} skill setup --agent pi >/dev/null
          fi
        '';
      }
    ];

    xdg.configFile = mkIf (!cfg.mutableUserSettings && cfg.userSettings != { }) {
      "rex-rune/workspace.json" = {
        source = settingsFile;
        force = true;
      };
    };
  };
}
