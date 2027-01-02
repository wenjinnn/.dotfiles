{
  programs.ssh = {
    enable = true;
    extraOptionOverrides.SetEnv = {
      TERM = "xterm-256color";
    };
    includes = [ "~/.ssh/config.local" ];
    settings = {
      nixos-wsl.Port = 2222;
    };
  };
}
