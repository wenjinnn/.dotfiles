{
  config,
  me,
  pkgs,
  ...
}:
{
  environment.systemPackages = [ pkgs.cachix ];

  sops.secrets.CACHIX_TOKEN = {
    owner = me.username;
    mode = "0400";
  };

  environment.sessionVariables.CACHIX_AUTH_TOKEN_FILE = config.sops.secrets.CACHIX_TOKEN.path;
}
