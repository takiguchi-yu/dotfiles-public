{
  pkgs,
  username,
  homeDirectory,
  profile,
  ...
}:

# どの PC にも入れる最小構成（setup.sh --minimal はこれだけを入れる）。home.nix がこれに足す。
# nodejs だけは最小構成の PC に限る（home.packages のコメント）。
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
  ]
  # LazyVim の言語 extras（typescript・json・yaml・markdown）の LSP を mason が npm で入れる。
  # 主に使う PC は asdf の node（~/.tool-versions）を使うので、zsh などで PATH の先に来ないよう最小構成だけに入れる
  ++ pkgs.lib.optionals (profile == "minimal") [ pkgs.nodejs ];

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

  programs.home-manager.enable = true;
}
