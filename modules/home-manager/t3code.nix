{ ... }:
{
  # Keep local access while allowing T3 Code clients on LAN and the tailnet.
  home.file.".t3/service.env".text = ''
    T3CODE_LAN=true
  '';
  systemd.user.services.t3code.Service.Environment = [ "T3CODE_LAN=true" ];

  programs.t3code = {
    enable = true;
    server.enable = true;
  };
}
