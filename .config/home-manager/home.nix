{
  pkgs,
  ...
}:

# 主に使う PC の構成。core.nix（最小構成）に足すものだけを書く。
{
  imports = [ ./core.nix ];

  home.packages = with pkgs; [
    lefthook
    mysql84
    postgresql_18
    golangci-lint
    ollama
    python3
    pipx
    gitleaks
    glow
  ]
  # 公式バイナリを取り込むので、配布物を確かめた環境だけに入れる
  ++ pkgs.lib.optionals (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") [
    (pkgs.callPackage ./pkgs/mermaid-ascii.nix { })
  ];

  programs.java = {
    enable = true;
    package = pkgs.jdk21;
  };
}
