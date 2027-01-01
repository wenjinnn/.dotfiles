{
  inputs,
  config,
  lib,
  pkgs,
  ...
}:
let
  nvimDir = "${config.home.sessionVariables.DOTFILES}/xdg/config/nvim";
  linkNvim = path: config.lib.file.mkOutOfStoreSymlink "${nvimDir}/${path}";
in
{
  home.packages = (
    with pkgs;
    [
      neovim-remote
      # lsp related
      jdt-language-server
      lombok
      emmylua-ls
      bash-language-server
      vue-language-server
      vscode-langservers-extracted
      nur.repos.wenjinnn.lemminx-maven
      clang-tools
      nixd
      rust-analyzer
      typescript-language-server
      vtsls
      vue-language-server
      yaml-language-server
      vim-language-server
      texlab
      taplo
      gopls
      tinymist
      basedpyright
      # linter
      vale
      eslint
      sqlfluff
      ruff
      # formatter
      stylua
      libxml2
      alejandra
      nixfmt
      rustfmt
      prettier
      # for nvim-treesitter
      tree-sitter
      # for kulala.nvim
      grpcurl
      websocat
      openssl
      # for vim-dadbod
      mariadb
      redis
      oracle-instantclient
    ]
  );
  xdg.configFile = {
    "nvim/after".source = linkNvim "after";
    "nvim/colors".source = linkNvim "colors";
    "nvim/lua".source = linkNvim "lua";
    "nvim/plugin".source = linkNvim "plugin";
    "nvim/snippets".source = linkNvim "snippets";
    "nvim/nvim-pack-lock.json".source = linkNvim "nvim-pack-lock.json";
    "vale/.vale.ini".text = ''
      MinAlertLevel = suggestion

      [*]
      BasedOnStyles = Vale
    '';
  };
  programs.neovim = {
    enable = true;
    package = inputs.neovim-nightly-overlay.packages.${pkgs.stdenv.hostPlatform.system}.default;
    viAlias = true;
    vimAlias = true;
    vimdiffAlias = true;
    defaultEditor = true;
    initLua = lib.mkOrder 2000 (builtins.readFile ../../xdg/config/nvim/init.lua);

    extraWrapperArgs = [
      "--suffix"
      "JAVA_TEST_PATH"
      ":"
      "${pkgs.vscode-java-test}/share/vscode/extensions/vscjava.vscode-java-test"
      "--suffix"
      "JAVA_DEBUG_PATH"
      ":"
      "${pkgs.vscode-java-debug}/share/vscode/extensions/vscjava.vscode-java-debug"
      "--suffix"
      "LOMBOK_PATH"
      ":"
      "${pkgs.lombok}/share/java"
      "--suffix"
      "VUE_LANGUAGE_SERVER_PATH"
      ":"
      "${pkgs.vue-language-server}/lib/language-tools/packages/language-server"
    ];
  };
}
