{
  me,
  ...
}:
{
  services.tailscale = {
    enable = true;
    openFirewall = true;
    extraUpFlags = [ "--login-server=https://hs.${me.domain}" ];
  };

  systemd.services.tailscaled.serviceConfig = {
    CPUWeight = 200;
    Nice = -5;
  };
}
