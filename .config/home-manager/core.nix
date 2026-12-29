{
  pkgs,
  username,
  homeDirectory,
  profile,
  ...
}:

# どの PC にも入れる最小構成（setup.sh --minimal はこれだけを入れる）。home.nix がこれに足す。
# nodejs と uv だけは最小構成の PC に限る（home.packages のコメント）。
{
  home.username = username;
  home.homeDirectory = homeDirectory;
  home.stateVersion = "25.11";

  home.packages = with pkgs; [
    neovim
    # LazyVim の検索（ファイル名と grep）が使う
    ripgrep
    fd
    gh
    jq
    # Docker CLI。デーモンは colima の VM で動かす（下の services.colima）
    docker
    docker-compose
    # このリポジトリの commit 前検査（lefthook.yml）が gitleaks を呼ぶ
    lefthook
    gitleaks
  ]
  # ~/.local/bin/mmd2txt（Claude Code の diagram スキルが罫線の図を描く）が呼ぶ。
  # 公式バイナリを取り込むので、配布物を確かめた環境だけに入れる
  ++ pkgs.lib.optionals (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") [
    (pkgs.callPackage ./pkgs/mermaid-ascii.nix { })
  ]
  # LazyVim の言語 extras（typescript・json・yaml・markdown）の LSP を mason が npm で入れる。
  # uv は Claude Code の plan-deck スキルが、スライドと台帳を組むスクリプトの実行に使う。
  # 主に使う PC は asdf の node と uv（~/.tool-versions）を使うので、zsh などで PATH の先に来ないよう最小構成だけに入れる
  ++ pkgs.lib.optionals (profile == "minimal") [
    pkgs.nodejs
    pkgs.uv
  ];

  # シェルに依存しない PATH の追加
  home.sessionPath = [
    "$HOME/.local/bin"
  ];

  programs.fish = {
    enable = true;

    # エイリアスの設定
    shellAliases = {
      ls = "ls -p -G";
      la = "ls -A";
      ll = "ls -l";
      lla = "ll -A";
      g = "git";
      c = "clear";
      hm = "home-manager";
      hms = "home-manager switch --impure";
      nixu = "cd ~/.config/home-manager/ && nix flake update && cd -";
      glow = "glow -w $COLUMNS";
      # claude = "headroom wrap claude";
      # copilot = "headroom wrap copilot";
    };

    # ASDFの設定とCopilot用関数の直接定義
    shellInit = ''
      # nix の PATH（~/.nix-profile/bin など）は nix-daemon が足す。
      # /etc/zshrc・/etc/bashrc を通らない起動経路（Ghostty の shell: 経由、herdr）でも効くよう fish 側で読む
      if test -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
          source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
      end

      set fish_greeting ""

      # Claude Code は herdr を画像の描ける端末と見なさず、会話の中の画像（貼り付け・Read・スクリーンショット）を出さない。
      # herdr の中でだけ、描けると教える。描けない端末では枠だけになるので、値を受け継ぐもの（herdr から起動した VS Code など）では消す
      if test "$TERM_PROGRAM" = herdr
          set -gx CLAUDE_CODE_FORCE_TERMINAL_IMAGES 1
      else
          set --erase CLAUDE_CODE_FORCE_TERMINAL_IMAGES
      end

      # ASDF configuration code
      if test -z $ASDF_DATA_DIR
          set _asdf_shims "$HOME/.asdf/shims"
      else
          set _asdf_shims "$ASDF_DATA_DIR/shims"
      end

      # Do not use fish_add_path because it potentially changes the order
      if not contains $_asdf_shims $PATH
          set -gx --prepend PATH $_asdf_shims
      end
      set --erase _asdf_shims
    '';
  };

  # .envrc でディレクトリごとに Claude Code のアカウント（CLAUDE_CONFIG_DIR）や gh の設定を切り替えるので、どの PC にも入れる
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

  # colima 本体もここで入る。主に使う PC は、ログインのたびに launchd が default の VM を起動する
  # （Mac を再起動した日に Docker が止まったままにならないように）。最小構成の PC は使うときに `colima start` する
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
    isService = profile != "minimal";
    setDockerHost = false;
    # colima が書いた colima.yaml が既にある PC でも hms が止まらないよう、リンクにせず既存のファイルへ上書きでマージする
    mutableSettings = true;
    # 既定の 2 CPU・2 GiB ではビルドや複数のコンテナで足りないので増やす。変えた値は次の `colima start` から効く
    # hms が作る colima.yaml はこの 2 項目だけなので、colima がまだ全項目を書いていない新しい PC では colima がこれを無視し、既定値で起動する
    # （colima は runtime の無い colima.yaml を読まない。全項目を書くと colima の既定の変化に追従できないので書かない）。
    # 新しい PC では一度だけ `colima start --cpu 4 --memory 8` を実行し、全項目の入った colima.yaml を colima に書かせる。
    # 主に使う PC は launchd が先に起動しているので、上の bootout と `colima stop` をしてから実行し、bootstrap し直す
    settings = {
      cpu = 4;
      memory = 8;
    };
  };

  programs.home-manager.enable = true;
}
