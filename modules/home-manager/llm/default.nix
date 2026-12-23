{
  pkgs,
  lib,
  config,
  outputs,
  ...
}:
let
  anthropic-skills = pkgs.fetchFromGitHub {
    owner = "anthropics";
    repo = "skills";
    rev = "c82f95bc9d46711013adb11f692bcd915f559ce0";
    sha256 = "sha256-nRGOpLtU+chTbXIm5j9nKTLWFhGz4I16NF3f0GAZibU=";
  };
  juliusbrussee-caveman = pkgs.fetchFromGitHub {
    owner = "JuliusBrussee";
    repo = "caveman";
    rev = "c5fea1e0b4f1a619f1c92f0ca5faa78d746bff97";
    sha256 = "sha256-Hra/NLY0SHebQ/UtflCmbmQ2+jGlYnNFcRpi0lqNTpE=";
  };
  obra-superpowers = pkgs.fetchFromGitHub {
    owner = "obra";
    repo = "superpowers";
    rev = "522986dabe61efd8bee711a6ffe30df679cf6195";
    sha256 = "sha256-uAzQlxQtuWLyT1XQqm/NOSzkT5TXpQgWLH+tUWMiXSM=";
  };
  mattpocock-skills-src = pkgs.fetchFromGitHub {
    owner = "mattpocock";
    repo = "skills";
    rev = "6634aff3416b6cd9cc6ac825ab68349096ff35eb";
    sha256 = "sha256-4hKYMz0//J5qbnQK8kNRJ5Vf/4oVByDMbnRZwazRuGM=";
  };
  dietrichgebert-ponytail = pkgs.fetchFromGitHub {
    owner = "DietrichGebert";
    repo = "ponytail";
    rev = "c01848810e995f356b91dfcf5d1d24fa8c5dda67";
    sha256 = "sha256-HEOaEVuNmyjMYNSpZwHJxjfgYRbBqvaqqzYOs4zl7g8=";
  };
  ppt-master-skill-src = pkgs.fetchFromGitHub {
    owner = "hugohe3";
    repo = "ppt-master";
    rev = "54e7cf09fe9ce31d82360ab84c9e54a20865c460";
    sha256 = "sha256-4a+0xkvY7vxSELFr9qFheqOybesqjiJ3YLGnnLfXJVQ=";
  };
  ppt-master-skill = "${ppt-master-skill-src}/skills/ppt-master";
  xlsx = "${anthropic-skills}/skills/xlsx";
  pi-subagents-typebox = pkgs.stdenvNoCC.mkDerivation {
    pname = "pi-subagents-typebox";
    version = "1.4.10";
    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/typebox/-/typebox-1.4.10.tgz";
      hash = "sha512-J4vXsQP+0BgbTD/VXngh2nNvCYDoOUmxX86q3f3CMXDns2O5P5HNezEspzwH3pBztHDy6rFQb6X6FqoXsZocqA==";
    };
    nativeBuildInputs = [ pkgs.gnutar ];
    dontUnpack = true;
    installPhase = ''
      mkdir -p "$out"
      tar -xzf "$src" --strip-components=1 -C "$out"
    '';
  };
  docx = "${anthropic-skills}/skills/docx";
  pptx = "${anthropic-skills}/skills/pptx";
  pdf = "${anthropic-skills}/skills/pdf";
  doc-coauthoring = "${anthropic-skills}/skills/doc-coauthoring";
  skill-creator = "${anthropic-skills}/skills/skill-creator";
  ponytail-skills =
    lib.mapAttrs'
      (name: _: lib.nameValuePair "ponytail-${name}" "${dietrichgebert-ponytail}/skills/${name}")
      (
        lib.filterAttrs (_: type: type == "directory") (
          builtins.readDir "${dietrichgebert-ponytail}/skills"
        )
      );
  caveman-skill = "${juliusbrussee-caveman}/skills";
  # Enumerate mattpocock skills from all categories
  mattpocock-skills = lib.concatMapAttrs (
    category: _:
    let
      categoryDir = "${mattpocock-skills-src}/skills/${category}";
    in
    if builtins.pathExists categoryDir then
      lib.mapAttrs' (name: _: lib.nameValuePair "matt-${name}" "${categoryDir}/${name}") (
        lib.filterAttrs (_: type: type == "directory") (builtins.readDir categoryDir)
      )
    else
      { }
  ) (builtins.readDir "${mattpocock-skills-src}/skills");
  claude-plugins-official = pkgs.fetchFromGitHub {
    owner = "anthropics";
    repo = "claude-plugins-official";
    rev = "c9308d8f85c0dd11919e9c9620743e5246980241";
    sha256 = "sha256-URuxIAZKCaFV7MkCvO2aEQgp2JZGwfwFx2S6+on+L1Y=";
  };
  personnal-skill = ./skills;
  # Copy a skill dir and add `disable-model-invocation: true` to its SKILL.md
  # frontmatter: the skill stays out of the system prompt (model won't
  # auto-trigger it) but remains invocable via /skill:name.
  # Idempotent: many upstream skills already declare the flag — skip those.
  slashOnlySkill =
    skillDir:
    pkgs.runCommand "slash-only-${builtins.baseNameOf skillDir}" { } ''
      mkdir -p $out
      cp -r ${skillDir}/. $out/
      chmod +w $out/SKILL.md
      # only insert when the frontmatter doesn't already have it
      if ! grep -q '^disable-model-invocation:' $out/SKILL.md; then
        sed -i '2i disable-model-invocation: true' $out/SKILL.md
      fi
    '';
  # Matt Pocock skills: provide exactly as upstream ships them — no
  # disable-model-invocation injection. Skills whose upstream SKILL.md
  # already declares the flag stay slash-only on their own.
  # Experimental and non-current-development skills: keep out of Pi entirely.
  mattExcluded = [
    "claude-handoff"
    "git-guardrails-claude-code"
  ];
  mattName = key: lib.strings.removePrefix "matt-" key;
  mattpocock-adjusted = lib.filterAttrs (
    key: _: !(lib.elem (mattName key) mattExcluded)
  ) mattpocock-skills;
in
{

  imports = with outputs.homeManagerModules; [
    oh-my-pi
    pi-plugins
    pi-theme
  ];

  home.packages =
    with pkgs;
    [
      # mcp-nixos
      # claude-agent-acp
      # codex-acp
      pi-acp
    ]
    ++ lib.optionals (pkgs.stdenv.hostPlatform.system == "x86_64-linux") [ qmd ];

  home.file.".pi/agent/npm/node_modules/pi-subagents/node_modules/typebox" = {
    source = pi-subagents-typebox;
  };

  programs =
    let
      sops-exec-env = "${lib.getExe pkgs.sops} exec-env ${config.home.sessionVariables.SOPS_SECRETS}";
    in
    {
      bash = {
        shellAliases = {
          gemini = ''
            env GEMINI_API_KEY="$(sops exec-env $SOPS_SECRETS 'echo -n $GEMINI_API_KEY')" \
            GOOGLE_CLOUD_PROJECT="$(sops exec-env $SOPS_SECRETS 'echo -n $GOOGLE_CLOUD_PROJECT')" \
            gemini
          '';
        };
      };
      mcp = {
        enable = true;
        servers = {
          # nixos = {
          #   enable = true;
          #   # command = "mcp-nixos";
          # };
        };
      };
      claude-code = {
        enable = false;
        enableMcpIntegration = true;
        marketplaces = {
          anthropic-skills = anthropic-skills;
          claude-plugins-official = claude-plugins-official;
          obra-superpowers = obra-superpowers;
          juliusbrussee-caveman = juliusbrussee-caveman;
          dietrichgebert-ponytail = dietrichgebert-ponytail;
        };
        settings = {
          # deepseek integration
          # apiKeyHelper = "${lib.getExe pkgs.sops} exec-env ${config.home.sessionVariables.SOPS_SECRETS} 'echo -n $DEEPSEEK_API_KEY'";
          # env = {
          #   ANTHROPIC_BASE_URL="https://api.deepseek.com/anthropic";
          #   ANTHROPIC_MODEL="deepseek-v4-pro[1m]";
          #   ANTHROPIC_DEFAULT_OPUS_MODEL="deepseek-v4-pro[1m]";
          #   ANTHROPIC_DEFAULT_SONNET_MODEL="deepseek-v4-pro[1m]";
          #   ANTHROPIC_DEFAULT_HAIKU_MODEL="deepseek-v4-flash";
          #   CLAUDE_CODE_SUBAGENT_MODEL="deepseek-v4-flash";
          #   CLAUDE_CODE_EFFORT_LEVEL="max";
          # };
          apiKeyHelper = "${sops-exec-env} 'echo -n $MIMO_API_KEY'";
          env = {
            ANTHROPIC_BASE_URL = "https://token-plan-cn.xiaomimimo.com/anthropic";
            ANTHROPIC_DEFAULT_HAIKU_MODEL = "mimo-v2.5-pro";
            ANTHROPIC_DEFAULT_OPUS_MODEL = "mimo-v2.5-pro[1m]";
            ANTHROPIC_DEFAULT_SONNET_MODEL = "mimo-v2.5-pro[1m]";
            ANTHROPIC_MODEL = "mimo-v2.5-pro[1m]";
            ANTHROPIC_REASONING_MODEL = "mimo-v2-pro[1m]";
          };
          statusLine = {
            command = "jq -r '\"\\(.model.display_name) | \\(.context_window.used_percentage // 0)% context | \\(.context_window.current_usage.input_tokens // 0) 📥 \\(.context_window.current_usage.output_tokens // 0) 📤 \\(.context_window.current_usage.cache_creation_input_tokens // 0) ✏️ \\(.context_window.current_usage.cache_read_input_tokens // 0) 📖 token | $\\((.cost.total_cost_usd // 0) | .*100 | round / 100) | 📁 \\(.workspace.current_dir) \"'";
            padding = 0;
            type = "command";
          };
          enabledPlugins = {
            "document-skills@anthropic-skills" = true;
            "skill-creator@claude-plugins-official" = true;
            "superpowers@obra-superpowers" = true;
            "caveman@juliusbrussee-caveman" = true;
            "ponytail@dietrichgebert-ponytail" = true;
          };
        };
      };
      codex = {
        enable = false;
        enableMcpIntegration = true;
        settings = {
          model_provider = "openrouter";
          model = "deepseek/deepseek-v4-pro";
          model_reasoning_effort = "high";

          model_providers = {
            openrouter = {
              auth = {
                command = "bash";
                args = [
                  "-c"
                  "${sops-exec-env} 'echo -n $OPENROUTER_API_KEY'"
                ];
              };
              name = "openrouter";
              base_url = "https://openrouter.ai/api/v1";
            };
          };
          tui.status_line = [
            "model-with-reasoning"
            "context-used"
            "total-input-tokens"
            "total-output-tokens"
            "current-dir"
            "git-branch"
            "branch-changes"
          ];
        };
        skills = {
          inherit
            doc-coauthoring
            skill-creator
            xlsx
            docx
            pptx
            pdf
            caveman-skill
            ;
        }
        # // superpowers-skills
        // ponytail-skills
        // mattpocock-skills;
      };
      opencode = {
        enable = false;
        enableMcpIntegration = true;
        settings = {
          autoupdate = false;
          provider = {
            deepseek = {
              options = {
                apiKey = "{file:${config.sops.secrets.DEEPSEEK_API_KEY.path}}";
              };
            };
            xiaomi-token-plan-cn = {
              options = {
                apiKey = "{file:${config.sops.secrets.MIMO_API_KEY.path}}";
              };
            };
            google = {
              options = {
                apiKey = "{file:${config.sops.secrets.GEMINI_API_KEY.path}}";
              };
            };
            openrouter = {
              options = {
                apiKey = "{file:${config.sops.secrets.OPENROUTER_API_KEY.path}}";
              };
            };
          };
        };
        skills = {
          inherit
            doc-coauthoring
            skill-creator
            xlsx
            docx
            pptx
            pdf
            caveman-skill
            ;
        }
        # // superpowers-skills
        // ponytail-skills;
      };
      antigravity-cli = {
        enable = false;
        enableMcpIntegration = true;
      };
      pi-coding-agent = {
        enable = true;
        # pi-lens laufalsfalse $JDTLS_PATH and reads the
        # lombok jar from $PI_LENS_LOMBOK_JAR. Inject both only into pi's own
        # process environment (not the global shell env) by wrapping the pi
        # binary: JDTLS_PATH -> jdtls-pi-lens wrapper (no metadata files at
        # project root, shares nvim's jdtls cache, see pkgs/jdtls-pi-lens),
        # PI_LENS_LOMBOK_JAR -> the nixpkgs lombok jar used by nvim too.
        package = pkgs.writeShellScriptBin "pi" ''
          export JDTLS_PATH="${pkgs.jdtls-pi-lens}/bin/jdtls-pi-lens"
          export PI_LENS_LOMBOK_JAR="${pkgs.lombok}/share/java/lombok.jar"
          export LD_LIBRARY_PATH="${pkgs.alsa-lib}/lib:${pkgs.icu}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
          export PI_VOICE_FFMPEG_PATH="${pkgs.ffmpeg}/bin/ffmpeg"

          exec "${pkgs.pi-coding-agent}/bin/pi" "$@"
        '';
        extraPackages = [
          pkgs.nodejs
          pkgs.bun
        ];
        context = ./pi-context.md;
        # this option came form modules/home-manager/pi-plugins.nix
        agents = {
          # Custom pi-subagents agents → ~/.pi/agent/agents/
          "vision" = {
            source = ./agents/vision.md;
          };
        };
        models = {
          providers = {
            xiaomi-token-plan-cn = {
              apiKey = "!${sops-exec-env} 'echo -n $MIMO_API_KEY'";
            };
            deepseek = {
              apiKey = "!${sops-exec-env} 'echo -n $DEEPSEEK_API_KEY'";
            };
            google = {
              apiKey = "!${sops-exec-env} 'echo -n $GEMINI_API_KEY'";
            };
            openrouter = {
              apiKey = "!${sops-exec-env} 'echo -n $OPENROUTER_API_KEY'";
            };
            strata = {
              name = "Strata local";
              baseUrl = "http://nixos-minidesk.ts.wenjin.me:8080/v1";
              api = "openai-completions";
              apiKey = "strata";
              models = [
                {
                  id = "qwen4-35b-a3b-gsq-rco-iq2_s-abliterated";
                  name = "Qwen4 35B A3B (Strata)";
                  reasoning = true;
                  input = [
                    "text"
                    "image"
                  ];
                  cost = {
                    input = 0;
                    output = 0;
                    cacheRead = 0;
                    cacheWrite = 0;
                  };
                  contextWindow = 262144;
                  maxTokens = 8192;
                }
              ];
            };
          };
        };
        settings = {
          defaultProvider = "openai-codex";
          defaultModel = "gpt-6-luna";
          defaultThinkingLevel = "high";
          retry.maxRetries = 100;
          tuiMode = "regular";
          # quietStartup = true;
          subagents = {
            agentOverrides = {
              oracle = {
                model = "openai-codex/gpt-6.1-sol";
                thinking = "xhigh";
              };
              researcher = {
                model = "openai-codex/gpt-6.1-sol";
                thinking = "high";
              };
              reviewer = {
                model = "openai-codex/gpt-6.1-sol";
                thinking = "high";
              };
            };
          };
          # theme = "stylix" is owned by modules/home-manager/pi-theme.nix
          # (generates ~/.pi/agent/themes/stylix.json from the stylix palette).
          # Don't set a plain `theme` here or the two definitions collide;
          # disable via `programs.pi-coding-agent.stylixTheme = false`.
          enableInstallTelemetry = false;
          packages = [
            "npm:pi-lens"
            "npm:pi-intercom"
            "npm:pi-subagents"
            # Structured output resolves TypeBox from the Nix-managed Pi SDK.
            "npm:pi-web-access"
            "npm:context-mode"
            "npm:pi-memory"
            "npm:@earendil-works/pi-voice"
            "npm:@narumitw/pi-goal"
            "npm:@narumitw/pi-usage"
            "npm:@dietrichgebert/ponytail"
            "npm:@gotgenes/pi-permission-system"
            # Model-reviewed auto-permission: registers the "pi-auto-review"
            # authorizer chain link (codex-auto-review model) into
            # pi-permission-system's authorizerChain. Actively maintained
            # against pi 0.83 + pps v24 (this repo's stack).
            "npm:@erichll/pi-auto-review"
          ];
          skills = [
            # anthropic file-format skills: slash-only (long descriptions,
            # only needed when actually touching such files)
            (slashOnlySkill doc-coauthoring)
            (slashOnlySkill xlsx)
            (slashOnlySkill docx)
            (slashOnlySkill pptx)
            (slashOnlySkill pdf)
            # Keep the full presentation workflow available only by explicit command.
            (slashOnlySkill ppt-master-skill)
            # ./skills: nix-first stays realtime, nix-packing already
            # declares disable-model-invocation in its own frontmatter
            personnal-skill
          ]
          # ++ (lib.attrValues superpowers-skills)
          # ponytail installed separately as a pi plugin by the user
          ++ (lib.attrValues mattpocock-adjusted);
        };
        # Declarative config for individual plugins (pi-web-access, ...).
        # Managed via modules/home-manager/pi-plugins.nix.
        # Config lands at $XDG_CONFIG_HOME/pi/web-search.json (copy mode:
        # re-synced on every rebuild, stays writable between rebuilds).
        plugins = {
          "pi-lens" = {
            path = "${config.home.homeDirectory}/.pi-lens/config.json";
            config.ui.compactLspStatus = true;
          };
          "pi-web-access" = {
            config = {
              workflow = "auto-summary";
            };
          };
          "pi-permission-system" = {
            # Danger-command guardrail only: everything is allowed by
            # default; only destructive/privileged commands prompt or
            # are blocked. Auto-approve is session-scoped, not plugin config.
            # Semantics (docs/configuration.md): each command in a chain
            # is matched independently, most restrictive wins
            # (deny > ask > allow), last matching pattern wins.
            config = {
              debugLog = false;
              permissionReviewLog = true;
              # Model-reviewed auto-permission (Codex-style): when a
              # permission check lands on "ask", the pi-auto-review authorizer
              # link (from @erichll/pi-auto-review) consults the
              # codex-auto-review model first; only a non-defer verdict skips
              # the human prompt. Fail-closed: an unavailable review denies
              # (failureMode "deny", not defer) so a broken reviewer can
              # never become a silent allow.
              authorizerChain = [
                "pi-auto-review"
              ];
              permission = {
                # Universal fallback: allow every tool by default.
                "*" = "allow";
                bash = {
                  # Catch-all first; specific rules below override it.
                  "*" = "allow";
                  # deny — filesystem-level destruction an agent has no
                  # legitimate reason to run.
                  "mkfs*" = {
                    action = "deny";
                    reason = "Formatting a filesystem is destructive and irreversible";
                  };
                  "fdisk *" = {
                    action = "deny";
                    reason = "Disk partitioning is destructive and irreversible";
                  };
                  "parted *" = {
                    action = "deny";
                    reason = "Disk partitioning is destructive and irreversible";
                  };
                  "shred *" = {
                    action = "deny";
                    reason = "Secure erase is destructive and irreversible";
                  };
                  # ask — dangerous but sometimes legitimate; confirm first.
                  "rm -rf *" = "ask";
                  "rm -fr *" = "ask";
                  # /tmp scratch cleanup is routine agent work — allow un-prompted.
                  # Later rules win over "rm -rf *" above (last-match-wins).
                  "rm -rf /tmp/*" = "allow";
                  "rm -fr /tmp/*" = "allow";
                  "nix build *" = "allow";
                  "git clean -f*" = "ask";
                  "git reset --hard *" = "ask";
                  "ssh *" = "ask";
                  "sudo *" = "ask";
                  "git push *" = "ask";
                  "npm publish *" = "ask";
                  "shutdown *" = "ask";
                  "reboot *" = "ask";
                  "poweroff *" = "ask";
                  "dd *" = "ask";
                };
              };
            };
          };
          "pi-auto-review" = {
            # Codex-style auto permission review (Claude Code Auto-mode
            # analogue). Model decision on "ask": allow/deny/defer. Uses the
            # openai-codex provider's codex-auto-review model (synthesized
            # from the provider template when not in the model store), so it
            # reuses your existing Codex OAuth login — no extra key.
            #
            # Notable defaults (differ from @mzwing/pi-permission-auto-review):
            # - failureMode "defer" (explicit): when the review cannot run
            #   (model/auth/timeout/parse), fall back to the human prompt
            #   instead of blocking outright.
            # - autoConfirmBoundedAllows ["external_directory","path"]: a
            #   model allow on a bounded surface is bound to the immediately
            #   following local permission dialog and auto-confirms it in the
            #   TUI (10s expiry, one-use, v24 compatibility bridge).
            # - circuit breaker: 3 consecutive or 10/50 recent denials stop
            #   automatic review until the next turn.
            config = {
              model = "openai-codex/codex-auto-review";
              # Defer to the human prompt when the review cannot run (the
              # package default is "deny" — fail-closed).
              failureMode = "defer";
              # reasoning = "low";    # default
              # timeoutMs = 45000;    # default
            };
          };
        };
        keybindings = {
          "tui.editor.cursorUp" = [
            "up"
            "ctrl+p"
          ];
          "tui.editor.cursorDown" = [
            "down"
            "ctrl+n"
          ];
          "tui.editor.cursorLeft" = [
            "left"
            "ctrl+b"
          ];
          "tui.editor.cursorRight" = [
            "right"
            "ctrl+f"
          ];
          "tui.select.up" = [
            "up"
            "ctrl+p"
          ];
          "tui.select.down" = [
            "down"
            "ctrl+n"
          ];
          "app.model.cycleForward" = [ "ctrl+alt+p" ];
          # C-n/C-p are occupied by selection movement; remap picker actions.
          "app.session.togglePath" = [ "ctrl+alt+l" ];
          "app.session.toggleNamedFilter" = [ "ctrl+shift+n" ];
          "app.models.toggleProvider" = [ "ctrl+alt+v" ];
        };
        files."mcp.json" = {
          path = "${config.home.homeDirectory}/.pi/agent/mcp.json";
          mode = "copy";
          text = builtins.toJSON {
            "$schema" = "https://pi.dev/schemas/mcp.schema.json";
            mcpServers.speech = {
              command = "${pkgs.pi-piper-tts-mcp}/bin/pi-piper-tts-mcp";
              args = [ ];
              env = {
                PI_PIPER_MODEL_DIR = "${config.home.homeDirectory}/.local/share/pi-tts/models";
                PI_PIPER_OUTPUT_DIR = "${config.home.homeDirectory}/.local/share/pi-tts/output";
              };
              description = "Local Mandarin Piper text-to-speech; synthesize and play speech.";
              exposure = "direct";
              timeout = 600;
            };
          };
        };
      };
    };
}
