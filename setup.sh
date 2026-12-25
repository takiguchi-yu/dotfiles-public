#!/usr/bin/env bash
# 新しい PC で設定をホームに展開する。何度実行しても同じ状態になる。
#
#   ./setup.sh                 ローカル設定が無いものだけ入力を求める
#   ./setup.sh --reconfigure   ローカル設定を入力し直す
#   ./setup.sh --yes           確認をすべて y で進める
#   ./setup.sh --no-skills     外部スキルを入れ直さない
#   ./setup.sh --minimal       最小構成（core.nix・@minimal の行・Brewfile.minimal・Claude Code とスキル）だけを入れる。
#                              一度付けると、以後は付けなくても最小構成になる（ローカル設定 profile に残る）
# shellcheck disable=SC2088 # メッセージ中の ~ は表示用
source "$(dirname "$0")/lib/dotfiles.sh"

RECONFIGURE=0
RESTORE_SKILLS=1
MINIMAL=0
for arg in "$@"; do
  case "$arg" in
    --reconfigure) RECONFIGURE=1 ;;
    --yes) ASSUME_YES=1 ;;
    --no-skills) RESTORE_SKILLS=0 ;;
    --minimal) MINIMAL=1 ;;
    *) die "不明な引数です: $arg" ;;
  esac
done

# --- 1. 前提 ------------------------------------------------------------------
check_platform() {
  [ "$(uname -s)" = Darwin ] || die "macOS 専用です"
}

# --- 2. nix -------------------------------------------------------------------
# https://github.com/DeterminateSystems/nix-installer
# nix を入れたのと同じシェルから再実行すると PATH に nix が無いので、入っていれば先に読み込む。
NIX_DAEMON_SH=/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
ensure_nix() {
  if ! command -v nix >/dev/null && [ -e "$NIX_DAEMON_SH" ]; then
    # 親のシェルで一度読んだ印が残っていると、nix-daemon.sh は PATH を足さずに戻る
    unset __ETC_PROFILE_NIX_SOURCED
    # shellcheck disable=SC1090
    . "$NIX_DAEMON_SH"
  fi
  if command -v nix >/dev/null; then return; fi
  info "nix をインストールします"
  curl -fsSL https://install.determinate.systems/nix | sh -s -- install --no-confirm
  # shellcheck disable=SC1090
  . "$NIX_DAEMON_SH"
}

# --- 3. ローカル設定 ----------------------------------------------------------
# 入力を求める。既定値があれば Enter でそれを使う。
ask() { # <変数名> <見出し> [既定値]
  local answer
  read -r -p "$2${3:+ [$3]}: " answer </dev/tty
  printf -v "$1" '%s' "${answer:-${3:-}}"
}

ask_secret() { # <変数名> <見出し>
  local answer
  read -r -s -p "$2: " answer </dev/tty
  echo
  printf -v "$1" '%s' "$answer"
}

needs_local() { [ "$RECONFIGURE" = 1 ] || [ ! -e "$LOCAL_DIR/$1" ]; }

# 旧配置（~/.gitconfig-work など）に値があれば、それを既定値にする。
old_git_value() { git config --file "$1" "$2" 2>/dev/null || true; }

write_git_identity() { # <ローカル設定名> <見出し> <旧ファイル> <ssh 鍵を聞くか>
  local name email key file="$LOCAL_DIR/$1"
  needs_local "$1" || return 0
  info "$2 の git ユーザー"
  ask name "  user.name" "$(old_git_value "$3" user.name)"
  ask email "  user.email" "$(old_git_value "$3" user.email)"
  # 上書きするのはユーザーと鍵だけ。手で足した値（secrets.allowed など）は残す。
  git config --file "$file" user.name "$name"
  git config --file "$file" user.email "$email"
  if [ "$4" = yes ]; then
    key="$(old_git_value "$3" core.sshCommand | sed -nE 's/.*-i ([^ ]+).*/\1/p')"
    ask key "  SSH 秘密鍵のパス（空なら ssh の既定）" "$key"
    [ -z "$key" ] || git config --file "$file" core.sshCommand "ssh -i $key -o IdentitiesOnly=yes -F /dev/null"
  fi
}

write_copilot_overlay() {
  local name="copilot-mcp-config.json" base="$DOTFILES_DIR/.copilot/mcp-config.json" server token overlay='{}'
  needs_local "$name" || return 0
  info "GitHub Copilot CLI の MCP サーバーのトークン（空なら設定しない）"
  for server in $(jq -r '.mcpServers | to_entries[] | select(.value.headers.Authorization) | .key' "$base"); do
    ask_secret token "  $server"
    [ -z "$token" ] && continue
    overlay="$(jq --arg s "$server" --arg t "Bearer $token" '.mcpServers[$s].headers.Authorization = $t' <<<"$overlay")"
  done
  (umask 077 && printf '%s\n' "$overlay" >"$LOCAL_DIR/$name")
}

write_claude_overlay() {
  local name="claude-settings.json"
  needs_local "$name" || return 0
  [ -e "$LOCAL_DIR/$name" ] && return 0 # 手で書く内容なので、作り直しでも消さない
  echo '{}' >"$LOCAL_DIR/$name"
  info "$LOCAL_DIR/$name を作りました。業務用の env・許可ルール・フックはここに書きます（README 参照）"
}

# 追加プロファイルの名前。~/.claude-personal がある PC は、個人プロファイルだけを使う構成なので personal を書く。
write_claude_profiles() {
  [ -e "$CLAUDE_PROFILES_FILE" ] && return 0
  mkdir -p "$LOCAL_DIR"
  cat >"$CLAUDE_PROFILES_FILE" <<'EOF'
# Claude Code の追加プロファイルの名前（1 行 1 つ）。~/.claude-<名前> を作り、.envrc の CLAUDE_CONFIG_DIR で選ぶ。
# 例: personal（主プロファイルが勤務先のアカウントの PC で、個人契約のアカウントを使う）
#     <取引先名>（取引先から支給されたアカウントを、その取引先のディレクトリでだけ使う）
EOF
  if [ -d "$HOME/.claude-personal" ]; then echo personal >>"$CLAUDE_PROFILES_FILE"; fi
}

write_import_ignore() {
  [ -e "$LOCAL_DIR/import-ignore" ] && return 0
  cat >"$LOCAL_DIR/import-ignore" <<'EOF'
# 取り込みの対象にしないホームのパス（glob）。業務専用ファイルなど、公開リポジトリに入れないものを書く。
# 例: .claude/skills/some-internal-skill
EOF
}

# gitleaks で検出する秘匿値。git のユーザー情報と、追加で入力した語から作る。
write_gitleaks_rules() {
  local words extra
  needs_local gitleaks.toml || return 0
  info "公開リポジトリに入れたくない語（組織名・業務システム名など。カンマ区切り、空でも可）"
  ask extra "  語"
  words="$(
    {
      for f in gitconfig gitconfig-work gitconfig-personal; do
        git config --file "$LOCAL_DIR/$f" user.email 2>/dev/null || true
      done
      tr ',' '\n' <<<"$extra"
    } | sed -E 's/^ +| +$//g' | grep -v '^$' | sort -u |
      sed -E 's/[][\\.^$*+?(){}|]/\\&/g' | paste -sd '|' -
  )"
  [ -n "$words" ] || return 0
  cat >"$LOCAL_DIR/gitleaks.toml" <<EOF
# setup.sh が生成する。作り直すには ./setup.sh --reconfigure
[[rules]]
id = "dotfiles-local-secret"
description = "ローカル設定に登録した秘匿値"
regex = '''(?i)($words)'''
EOF
}

write_git_identities() {
  mkdir -p "$LOCAL_DIR"
  chmod 700 "$LOCAL_DIR"
  write_git_identity gitconfig "既定（~/git/work・~/git/dev・~/git/clients 以外）" "$HOME/.gitconfig" no
  write_git_identity gitconfig-work "~/git/work 配下" "$HOME/.gitconfig-work" yes
  # 旧名 gitconfig-private のローカル設定が残る PC では、手で足した値ごと gitconfig-personal に引き継ぐ。
  [ -e "$LOCAL_DIR/gitconfig-private" ] && [ ! -e "$LOCAL_DIR/gitconfig-personal" ] &&
    mv "$LOCAL_DIR/gitconfig-private" "$LOCAL_DIR/gitconfig-personal"
  write_git_identity gitconfig-personal "~/git/dev・~/git/clients 配下" "$HOME/.gitconfig-private" yes
}

# flake.nix と manifest が読む。最小構成から主に使う PC の構成に戻すときは、このファイルを消して再実行する。
write_profile() {
  mkdir -p "$LOCAL_DIR"
  chmod 700 "$LOCAL_DIR"
  echo minimal >"$PROFILE_FILE"
  info "最小構成にしました（${PROFILE_FILE}）"
}

write_local_config() {
  write_git_identities
  write_copilot_overlay
  write_claude_overlay
  write_claude_profiles
  write_import_ignore
  write_gitleaks_rules
}

# --- 4. リンク ----------------------------------------------------------------
# home-manager は既存の実体があると止まるので、先に退避する。
# ホームで変更していた内容は、退避先に残る。取り込みたいときは ./import.sh を先に実行する。
# 実体か、リポジトリ以外を指すリンクがあれば退避が要る。
needs_evacuation() { # <ホームのパス> <リポジトリのパス>
  [ -e "$HOME/$1" ] || [ -L "$HOME/$1" ] || return 1
  ! links_to_repo "$1" "$2"
}

evacuate_conflicts() {
  local kind home repo child
  while IFS=$'\t' read -r kind home repo; do
    case "$kind" in
      link)
        if needs_evacuation "$home" "$repo"; then evacuate "$home"; fi
        ;;
      each)
        for child in "$DOTFILES_DIR/$repo"/*; do
          [ -e "$child" ] || continue
          if needs_evacuation "$home/$(basename "$child")" "$repo/$(basename "$child")"; then
            evacuate "$home/$(basename "$child")"
          fi
        done
        ;;
      alias)
        # 既に目的地を指していれば退避しない
        [ -e "$HOME/$home" ] || [ -L "$HOME/$home" ] || continue
        [ "$(readlink -f "$HOME/$home")" = "$(readlink -f "$HOME/$repo")" ] && continue
        evacuate "$home"
        ;;
    esac
  done < <(manifest)
}

link_home_manager_dir() {
  local rel=.config/home-manager
  links_to_repo "$rel" "$rel" && return 0
  if [ -e "$HOME/$rel" ] || [ -L "$HOME/$rel" ]; then evacuate "$rel"; fi
  mkdir -p "$HOME/.config"
  ln -s "$DOTFILES_DIR/$rel" "$HOME/$rel"
  info "リンクしました: ~/$rel -> $DOTFILES_DIR/$rel"
}

# --- 5. 外部スキル ------------------------------------------------------------
# skills CLI（npx skills）は skills.sh を使うので、組織のルールで使えない。GitHub から直接 clone して置く。
restore_external_skills() {
  local lock="$DOTFILES_DIR/.agents/.skill-lock.json" work urls url name path dir
  work="$(mktemp -d)"
  urls="$(jq -r '[.skills[].sourceUrl] | unique[]' "$lock")"
  info "外部スキルを GitHub から取得します"
  for url in $urls; do
    git clone --quiet --depth 1 "$url" "$work/$(external_skill_dir "$url")" &
  done
  wait
  for url in $urls; do
    dir="$work/$(external_skill_dir "$url")"
    if [ ! -d "$dir" ]; then
      warn "$url の復元に失敗しました"
      continue
    fi
    while IFS=$'\t' read -r name path; do
      install_external_skill "$name" "$dir/$(dirname "$path")"
    done < <(jq -r --arg u "$url" '.skills | to_entries[] | select(.value.sourceUrl == $u) | [.key, .value.skillPath] | @tsv' "$lock")
  done
  rm -rf "$work"
}

# clone 先の名前。所有者まで含めて、同じ名前のリポジトリの衝突を避ける。
external_skill_dir() { # <clone する URL>
  printf '%s-%s\n' "$(basename "$(dirname "$1")")" "$(basename "$1" .git)"
}

# 実体は ~/.agents/skills に置き、Claude Code の各プロファイルからリンクする。
install_external_skill() { # <スキル名> <clone したスキルのディレクトリ>
  local name="$1" src="$2" dest="$HOME/.agents/skills/$1" config
  if [ ! -f "$src/SKILL.md" ]; then
    warn "$name が配布元に見つからないので、今あるものを残しました"
    return 0
  fi
  mkdir -p "$dest"
  rsync -a --delete "$src/" "$dest/"
  for config in "$HOME/.claude" $(claude_profiles | sed "s|^|$HOME/.claude-|"); do
    mkdir -p "$config/skills"
    [ -e "$config/skills/$name" ] || ln -s "../../.agents/skills/$name" "$config/skills/$name"
  done
}

# --- 6. 自作スキル -----------------------------------------------------------
# 自作スキルとそのエージェントは別リポジトリ claude-skills にあり、その install.sh がプラグインとして入れる。
# マーケットプレイスの登録はホームのパスを含むので、主プロファイルの分はローカル設定に書く（ADR 0002）。
# ローカル設定への書き込みは compose_all より前に行う（prepare_claude_skills）。合成した settings.json と
# install.sh が書く分が一致するので「取り込んでいない変更」にならず、消したプラグインの鍵も合成で消える。
CLAUDE_SKILLS_DIR="${CLAUDE_SKILLS_DIR:-$HOME/git/dev/claude-skills}"
prepare_claude_skills() {
  if [ ! -d "$CLAUDE_SKILLS_DIR" ]; then
    confirm "自作スキル（claude-skills）を $CLAUDE_SKILLS_DIR に clone しますか" || return 0
    git clone https://github.com/takiguchi-yu/claude-skills.git "$CLAUDE_SKILLS_DIR"
  fi
  write_claude_skills_overlay
}
# 主プロファイルと各追加プロファイルのローカル設定に、マーケットプレイスと自作スキルを書く
write_claude_skills_overlay() {
  local name
  write_claude_skills_overlay_to claude-settings.json
  for name in $(claude_profiles); do
    write_claude_skills_overlay_to "claude-settings-$name.json"
  done
}
write_claude_skills_overlay_to() { # <ローカル設定名>
  local overlay="$LOCAL_DIR/$1" market="$CLAUDE_SKILLS_DIR/.claude-plugin/marketplace.json"
  mkdir -p "$LOCAL_DIR"
  [ -f "$overlay" ] || echo '{}' >"$overlay"
  jq --arg path "$CLAUDE_SKILLS_DIR" --slurpfile m "$market" '
    .extraKnownMarketplaces["claude-skills"] = {source: {source: "directory", path: $path}}
    | .enabledPlugins = (((.enabledPlugins // {}) | with_entries(select(.key | endswith("@claude-skills") | not))) + ([$m[0].plugins[].name | {key: "\(.)@claude-skills", value: true}] | from_entries))
  ' "$overlay" >"$overlay.tmp"
  mv "$overlay.tmp" "$overlay"
}
install_claude_skills() {
  [ -d "$CLAUDE_SKILLS_DIR" ] || return 0
  if ! command -v claude >/dev/null; then
    warn "claude CLI が無いので、自作スキルを飛ばしました。CLI を入れてから ./setup.sh を再実行してください。"
    return 0
  fi
  "$CLAUDE_SKILLS_DIR/install.sh"
  # 追加プロファイルの settings.json も、install.sh が書くマーケットプレイスと自作スキルをローカル設定に入れて合成しているので、書き込みは合成した分と一致する
  local name
  for name in $(claude_profiles); do
    CLAUDE_CONFIG_DIR="$HOME/.claude-$name" "$CLAUDE_SKILLS_DIR/install.sh"
  done
}

# --- 7. このリポジトリの commit 前検査 ----------------------------------------
install_git_hooks() {
  (cd "$DOTFILES_DIR" && lefthook install)
}

# --- 8. Homebrew --------------------------------------------------------------
# Homebrew 本体は入れない。インストールに管理者権限が要り、.pkg 版なら
# /etc/paths.d/homebrew も置かれて、どのシェルでも PATH が通るため、人が入れる。
install_brew_packages() { # <Brewfile の名前>
  local brew=/opt/homebrew/bin/brew file="$1"
  if [ ! -x "$brew" ]; then
    warn "Homebrew が無いので $file を飛ばしました。https://brew.sh の .pkg で入れてから再実行してください"
    return 0
  fi
  confirm "$file のパッケージとアプリを入れますか" || return 0
  "$brew" bundle --file "$DOTFILES_DIR/$file" || warn "$file の一部を入れられませんでした（上の出力を確認）"
}

# --- 9. Claude Code -----------------------------------------------------------
# 公式のネイティブ版（https://code.claude.com/docs/en/setup）。~/.local/bin/claude に入り、自分で更新する。
ensure_claude_code() {
  export PATH="$HOME/.local/bin:$PATH"
  command -v claude >/dev/null && return 0
  info "Claude Code をインストールします"
  curl -fsSL https://claude.ai/install.sh | bash || warn "Claude Code を入れられませんでした（上の出力を確認）"
}

main_minimal() {
  check_platform
  ensure_nix
  write_git_identities
  write_profile
  write_claude_profiles
  link_home_manager_dir
  evacuate_conflicts
  info "home-manager switch"
  home_manager_switch
  prepare_claude_skills
  compose_all
  install_git_hooks
  install_brew_packages Brewfile.minimal
  ensure_claude_code
  install_claude_skills
  if [ "$RESTORE_SKILLS" = 1 ] && confirm "外部スキルを .skill-lock.json から入れ直しますか"; then
    restore_external_skills
  fi
  command -v rtk >/dev/null || warn "rtk が無いので、Claude Code の Bash のフック（rtk hook claude）が失敗します。brew install rtk で入れてください"
  cat <<'EOF'

最小構成のセットアップが終わりました。次の手順は手動です。
  - herdr を使うなら、アプリ（brew install --cask penso/tap/herdr-gpui）と CLI を入れる
  - Ghostty を開き直すと fish が起動する
  - claude を起動してログインする
EOF
}

main() {
  if [ "$MINIMAL" = 1 ] || [ "$(current_profile)" = minimal ]; then
    main_minimal
    return
  fi
  check_platform
  ensure_nix
  write_local_config
  link_home_manager_dir
  evacuate_conflicts
  info "home-manager switch"
  home_manager_switch
  prepare_claude_skills
  compose_all
  ensure_claude_code
  install_claude_skills
  install_git_hooks
  install_brew_packages Brewfile
  if [ "$RESTORE_SKILLS" = 1 ] && confirm "外部スキルを .skill-lock.json から入れ直しますか"; then
    restore_external_skills
  fi
  cat <<'EOF'

セットアップが終わりました。次の手順は手動です。
  - twg の CLI を入れる（スキルも一緒に入る）
  - herdr の CLI を入れる（スキルは外部スキルとして入る）
  - claude CLI が無くて自作スキルを飛ばしたときは、CLI を入れて ./setup.sh を再実行する
  - 業務用の Claude Code 設定を ~/.config/dotfiles/local/claude-settings.json に書き、./setup.sh を再実行する
EOF
}

main
