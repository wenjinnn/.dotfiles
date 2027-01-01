{
  config,
  inputs,
  me,
  hostName,
  ...
}:
{
  imports = [ inputs.rex.homeManagerModules.default ];

  services.rex = {
    enable = true;
    extraListen = [ "${config.xdg.stateHome}/rex/rune.sock" ];
    tailscale = {
      enable = true;
      hostname = "${hostName}-rex";
      controlUrl = "https://hs.${me.domain}";
    };
  };
}
