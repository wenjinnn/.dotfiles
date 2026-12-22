{ pkgs, ... }:
let
  piper = pkgs.piper-tts.override {
    withAlignment = false;
    withHTTP = false;
    withJapanese = false;
    withTrain = false;
  };
  python = pkgs.python3.withPackages (ps: [ ps.mcp ]);
in
pkgs.writeShellApplication {
  name = "pi-piper-tts-mcp";
  runtimeInputs = [
    piper
    pkgs.pipewire
    pkgs.curl
  ];
  text = ''
    exec ${python}/bin/python3 ${./server.py}
  '';
}
