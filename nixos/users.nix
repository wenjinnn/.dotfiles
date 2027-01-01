{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  me,
  ...
}:
{
  # TODO: Configure your system-wide user settings (groups, etc), add more users as needed.
  users.groups.k3sconfig = { };

  users.users = {
    ${me.username} = {
      linger = true;
      # You can set an initial password for your user.
      # If you do, you can skip setting a root password by passing '--no-root-passwd' to nixos-install.
      # Be sure to change it (using passwd) after rebooting!
      isNormalUser = true;
      openssh.authorizedKeys.keys = [
        # TODO: Add your SSH public key(s) here, if you plan on using SSH to connect
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEtBUbTuGD34mJCUZp7hIFuDR9kACg4y8iWhjAPB5R66"
      ];
      home = "/home/${me.username}";
      # TODO: Be sure to add any other groups you need (such as networkmanager, audio, docker, etc)
      extraGroups = [
        "wheel"
        "networkmanager"
        "docker"
        "audio"
        "video"
        "libvirtd"
        "kvm"
        "samba"
        "sambashare"
        "aria2"
        "i2c"
        "k3sconfig"
      ];
    };
  };
}
