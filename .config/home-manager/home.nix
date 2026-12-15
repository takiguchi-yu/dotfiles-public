{
  pkgs,
  ...
}:

# 主に使う PC の構成。core.nix（最小構成）に足すものだけを書く。
{
  imports = [ ./core.nix ];

  home.packages = with pkgs; [
    mysql84
    postgresql_18
    golangci-lint
    ollama
    python3
    pipx
    glow
  ];

  programs.java = {
    enable = true;
    package = pkgs.jdk21;
  };
}
