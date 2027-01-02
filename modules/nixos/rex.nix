{
  config,
  inputs,
  me,
  ...
}:
{
  imports = [ inputs.rex.nixosModules.default ];

  services.rex = {
    enable = true;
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
