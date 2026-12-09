{ config, me, ... }:
{
  programs.atuin = {
    enable = true;
    enableBashIntegration = true;
    settings = {
      auto_sync = true;
      sync_frequency = "10m";
      sync_address = "http://atuin.ts.${me.domain}";
      key_path = config.sops.secrets.ATUIN_KEY.path;
    };
  };
}
