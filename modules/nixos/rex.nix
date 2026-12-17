{
  config,
  me,
  outputs,
  pkgs,
  ...
}:
let
  rexNixSource = builtins.fetchTarball {
    url = "https://pkgs.superlogical.com/rex/nix/stable/1.0.1.tar.gz";
    sha256 = "sha256-XsMHbwTwIsvGv53ffvOh1uXjt6u3FiDJWQxrCCQEXO0=";
  };
in
{
  imports = [ (import "${rexNixSource}/nixos-module.nix" outputs) ];

  services.rex = {
    enable = true;
    package = pkgs.rex;
    user = me.username;
    tailscale = {
      enable = true;
      hostname = "${config.networking.hostName}-rex";
      controlUrl = "https://hs.${me.domain}";
    };
  };
  users.users.${me.username}.extraGroups = [ "rex" ];
  environment.sessionVariables.REX_SERVER = "unix:///run/rex/server.sock";
}
