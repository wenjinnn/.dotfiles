{ pkgs, ... }: {

  home.packages = with pkgs; [
    socat
    duf
    cowsay
    file
    which
    tree
    traceroute
    gnused
    gnutar
    gawk
    zstd
    gnupg
    dust
    lsof
    zip
    unzipNLS
    glib
    killall
    autossh
    sshfs
    yq
    tokei
    w3m
    john
    dig
    nmap
    tldr
    ast-grep
    # nix related
    #
    # it provides the command `nom` works just like `nix`
    # with more details log output
    nix-output-monitor
    nixpkgs-review
    treefmt
  ];
  services = {
    gpg-agent = {
      enable = true;
      enableSshSupport = true;
      enableBashIntegration = true;
      enableExtraSocket = true;
      maxCacheTtl = 86400;
      defaultCacheTtl = 86400;
    };
  };
  programs = {
    # A well configured bash is batter then other amazing shells?
    # After all you can't avoid bash completely
    bash = {
      enable = true;
      enableVteIntegration = true;
      historyControl = [
        "erasedups"
        "ignoreboth"
      ];
    };
    # github cli
    gh = {
      enable = true;
    };
    direnv = {
      enable = true;
      enableBashIntegration = true;
      nix-direnv.enable = true;
      config = {
        load_dotenv = true;
      };
    };
    nix-index = {
      enable = true;
      enableBashIntegration = true;
    };
    fastfetch.enable = true;
    distrobox.enable = true;
    bat.enable = true;
    fd.enable = true;
    ripgrep = {
      enable = true;
      arguments = [
        "--glob=!.git/*"
        "--glob=!**/target"
        "--glob=!**/node_modules"
        "--glob=!**/tags"
        "--glob=!**/rime/*.dict.yaml"
        "--glob=!**/.direnv"
        "--smart-case"
        "--hidden"
        "--no-ignore-vcs"
      ];
    };
    btop = {
      enable = true;
      settings = {
        vim_keys = true;
      };
    };
    jq.enable = true;
    fzf = {
      enable = true;
      historyWidget.command = "";
      enableBashIntegration = true;
    };
    # batter z
    zoxide = {
      enable = true;
      enableBashIntegration = true;
      options = [ "--cmd z" ];
    };
    # batter ls
    lsd = {
      enable = true;
      enableBashIntegration = true;
      settings = {
        display = "all";
      };
    };
    gpg = {
      enable = true;
      settings.default-key = "5578 EA1D 8B63 7671 125D  8E90 8D45 D531 833E 80D0";
    };
  };
}
