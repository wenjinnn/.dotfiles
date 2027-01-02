# Add your reusable home-manager modules to this directory, on their own file (https://nixos.wiki/wiki/Module).
# These should be stuff you would like to share with others, not your personal configurations.
{
  # List your module files here
  # my-module = import ./my-module.nix;
  zsh = import ./zsh.nix;
  foot = import ./foot.nix;
  neovim = import ./neovim.nix;
  git = import ./git.nix;
  fcitx5 = import ./fcitx5.nix;
  theme = import ./theme.nix;
  fuzzel = import ./fuzzel.nix;
  ctags = import ./ctags.nix;
  yazi = import ./yazi.nix;
  mpv = import ./mpv.nix;
  mime = import ./mime.nix;
  git-sync = import ./git-sync.nix;
  gnome-terminal = import ./gnome-terminal.nix;
  tmux = import ./tmux.nix;
  wezterm = import ./wezterm.nix;
  lang = import ./lang.nix;
  vscode = import ./vscode.nix;
  translate-shell = import ./translate-shell.nix;
  aria2 = import ./aria2.nix;
  starship = import ./starship.nix;
  atuin = import ./atuin.nix;
  sops = import ./sops.nix;
  syncthing = import ./syncthing;
  mail = import ./mail.nix;
  zellij = import ./zellij.nix;
  mpd = import ./mpd.nix;
  rofi = import ./rofi.nix;
  waybar = import ./waybar.nix;
  waybar-vertical = import ./waybar-vertical.nix;
  wallpaper = import ./wallpaper.nix;
  rclone = import ./rclone.nix;
  niri = import ./niri.nix;
  kdeconnect = import ./kdeconnect.nix;
  udiskie = import ./udiskie.nix;
  de = import ./de.nix;
  easyeffects = import ./easyeffects.nix;
  llm = import ./llm;
  oh-my-pi = import ./oh-my-pi.nix;
  pi-plugins = import ./pi-plugins.nix;
  ghostty = import ./ghostty.nix;
  tuios = import ./tuios.nix;
  rex-rune = import ./rex-rune.nix;
  rex-server = import ./rex-server.nix;
  noctalia = import ./noctalia.nix;
  umbriel = import ./umbriel.nix;
  ssh = import ./ssh.nix;
  cli = import ./cli.nix;
}
