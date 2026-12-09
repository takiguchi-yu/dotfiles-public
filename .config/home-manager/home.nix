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
    docker
    docker-compose
    python3
    pipx
    gitleaks
    glow
  ]
  # 公式バイナリを取り込むので、配布物を確かめた環境だけに入れる
  ++ pkgs.lib.optionals (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") [
    (pkgs.callPackage ./pkgs/mermaid-ascii.nix { })
  ];

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    # AD 参加の Mac で AD がオフラインのとき、stdlib の
    # `~$rel_path` がユーザー名検索で 60 秒止まるため、
    # チルダを展開しない版で上書きする
    stdlib = ''
      user_rel_path() {
        local abs_path=''${1#-}
        if [[ -z $abs_path ]]; then return; fi
        if [[ -n $HOME ]]; then
          local rel_path=''${abs_path#"$HOME"}
          if [[ $rel_path != "$abs_path" ]]; then
            abs_path="~$rel_path"
          fi
        fi
        echo "$abs_path"
      }
    '';
  };

  # colima 本体もここで入る。ログインのたびに launchd が default の VM を起動する
  # （Mac を再起動した日に Docker が止まったままにならないように）
  # 止めるときは、先に launchd から外す（外さないと launchd が起動し直すことがある）:
  #   launchctl bootout gui/$(id -u)/org.nix-community.home.colima-default && colima stop
  # 自動起動に戻すときは、次のログインを待つか bootstrap する:
  #   launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/org.nix-community.home.colima-default.plist
  services.colima.enable = true;
  # stateVersion を 26.05 以上にすると既定が変わる（~/.config/colima に移って既存の VM が見えなくなり、
  # DOCKER_HOST も固定されて docker context の切り替えが効かなくなる）ので、今の挙動に固定する
  services.colima.colimaHomeDir = ".colima";
  # profiles を 1 キーでも書くとモジュールの既定（isActive・isService が true）が丸ごと置き換わるので、3 つとも書く
  services.colima.profiles.default = {
    isActive = true;
    isService = true;
    setDockerHost = false;
  };

  programs.java = {
    enable = true;
    package = pkgs.jdk21;
  };
}
