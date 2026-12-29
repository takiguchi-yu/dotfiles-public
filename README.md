# dotfiles

PC を替えても同じ作業環境を再現するための設定。macOS 専用。用語は [CONTEXT.md](CONTEXT.md)、主な判断は [docs/adr/](docs/adr/) にある。

## セットアップ

```sh
git clone git@github.com:takiguchi-yu/dotfiles-public.git ~/git/dev/dotfiles-public
cd ~/git/dev/dotfiles-public
./setup.sh
```

`setup.sh` がやること（何度実行しても同じ状態になる）。

1. nix が無ければ入れる（[Determinate Nix Installer](https://github.com/DeterminateSystems/nix-installer)）
2. 秘匿値を聞いて、ローカル設定 `~/.config/dotfiles/local/` を作る（あるものは聞かない。聞き直すには `--reconfigure`）
3. `~/.config/home-manager` をこのリポジトリにリンクする
4. リンク先に実体があれば `~/.local/state/dotfiles/backup/<日時>/` に退避する
5. `home-manager switch --impure` で、`links.txt` の設定をリポジトリへのリンクにする
6. 合成ファイル（`settings.json` など）を、公開分とローカル設定から生成する
7. Claude Code が無ければ公式のネイティブ版で入れる。自作スキル [claude-skills](https://github.com/takiguchi-yu/claude-skills) を clone し（無ければ、確認のうえ）、その `install.sh` でプラグインとして主プロファイルと各追加プロファイルに入れる（マーケットプレイスの登録はローカル設定に書く）
8. このリポジトリの commit 前検査（lefthook + gitleaks）を有効にする
9. 確認のうえ、`Brewfile` のパッケージとアプリを `brew bundle` で入れる（Homebrew が無ければ飛ばす。先に [https://brew.sh](https://brew.sh) の .pkg で入れておく）
10. 確認のうえ、外部スキルを `.agents/.skill-lock.json` から入れ直す（`--no-skills` で飛ばす）

次は手動で行う。

- twg の CLI を入れる（スキルも一緒に入る）
- herdr の CLI を入れる（スキルは手順 10 の外部スキルとして入る）
- 業務用の Claude Code 設定を `~/.config/dotfiles/local/claude-settings.json` に書き、`./setup.sh` を再実行する

リポジトリを別の場所に置くときは、`DOTFILES_DIR`（claude-skills は `CLAUDE_SKILLS_DIR`）にそのパスを入れてから実行する。

### 最小構成（サブの PC）

fish・LazyVim・Ghostty・Claude Code（規定とスキル込み）だけを使う PC には、`--minimal` で入れる。先に Xcode Command Line Tools（`xcode-select --install`、git が入る）と Homebrew（[https://brew.sh](https://brew.sh) の .pkg）を入れておく。

```sh
git clone https://github.com/takiguchi-yu/dotfiles-public.git ~/git/dev/dotfiles-public
cd ~/git/dev/dotfiles-public
./setup.sh --minimal
```

| 入るもの | 入れ方 |
| --- | --- |
| fish・neovim・ripgrep・fd・node・uv・gh・jq・docker・docker-compose・colima・lefthook・gitleaks・mermaid-ascii | Nix（`core.nix`）。mermaid-ascii（mmd2txt が使う）は Apple Silicon だけに入る。colima の VM は自動で起動しないので、使うときに `colima start` する。初回だけ `colima start --cpu 4 --memory 8` で起動する（`core.nix` の `services.colima` のコメント） |
| fish・nvim・Ghostty・git・herdr・direnv・Claude Code（主プロファイルと追加プロファイル）の設定、mmd2txt | `links.txt` の `@minimal` の行をリンク。`settings.json` は公開分とローカル設定から合成 |
| git のユーザー（既定・work・private） | 対話で聞いてローカル設定に書く |
| Ghostty・フォント・rtk | `Brewfile.minimal` |
| Claude Code | 公式のネイティブ版 |
| 自作スキル・外部スキル | 通常と同じ手順 7・10 |

`setup.sh` は、通常の手順 2 のうち git のユーザーと追加プロファイルの名前以外を飛ばす。herdr の本体は手動で入れる。

- `~/.claude/settings.json` が実体で既にあると合成を飛ばすので、新しい PC では先に退避しておく
- rtk が無いと、`settings.json` の Bash のフックが失敗する

一度 `--minimal` で入れると、ローカル設定 `profile` に `minimal` が残り、以後の `./setup.sh` と `hms` も最小構成になる。主に使う PC の構成に戻すときは、`profile` を消して `./setup.sh` を再実行する。

## 構成

| パス | 役割 |
| --- | --- |
| `links.txt` | ホームとリポジトリの対応表。何をリンクし、何を合成し、何を取り込まないか |
| `setup.sh` | セットアップ |
| `Brewfile` | Homebrew で入れるもの（Nix で入るものと、MDM・App Store が配るアプリは書かない）。`Brewfile.minimal` を読み込む |
| `Brewfile.minimal` | 最小構成でも Homebrew で入れるもの（Ghostty・フォント） |
| `import.sh` | 取り込み（ホームにしかない設定をリポジトリに移す） |
| `lib/dotfiles.sh` | 上の 2 つが共有する処理（対応表の読み込み、合成） |
| `.config/home-manager/` | home-manager。`core.nix` が最小構成、`home.nix` がそれに足す分。`links.nix` が `links.txt` からリンクを作る |
| それ以外のドットファイル | ホームと同じパスに置いた設定の本体 |

## ローカル設定

`~/.config/dotfiles/local/` に置く。git では管理しない。

| ファイル | 中身 | 読むもの |
| --- | --- | --- |
| `gitconfig` / `gitconfig-work` / `gitconfig-personal` | git のユーザーと SSH 鍵 | `.gitconfig` の include |
| `claude-settings.json` | Claude Code の業務用設定（env、許可ルール、`autoMode`、フック） | 合成して `~/.claude/settings.json` に |
| `claude-settings-<名前>.json` | 追加プロファイル `<名前>` だけに入れる Claude Code の設定（自作スキルのマーケットプレイスは setup.sh が書く）。`~/.claude-<名前>/settings.json` を直接変えた分は setup.sh で退避されるので、残す設定はここに書く | 合成して `~/.claude-<名前>/settings.json` に |
| `copilot-mcp-config.json` | Copilot CLI の MCP トークン | 合成して `~/.copilot/mcp-config.json` に |
| `gitleaks.toml` | commit させない語（自分のアドレス、組織名など） | lefthook の gitleaks |
| `import-ignore` | 取り込まないパス（業務専用ファイルなど） | `import.sh` |
| `claude-profiles` | Claude Code の追加プロファイルの名前（1 行 1 つ。英数字と `.` `_` `-` だけ。`~/.claude-<名前>` を作る）。無ければ、`~/.claude-personal` がある PC は `personal` とみなす | `links.nix`・`setup.sh` |
| `profile` | `minimal` なら最小構成（無ければ主に使う PC の構成）。`setup.sh --minimal` が書く | `flake.nix`、`setup.sh`、`import.sh` |

`claude-settings.json` は `~/.claude/settings.json` と同じ形で、足したい部分だけを書く。
オブジェクトは重なり、配列は後ろに足され、それ以外の値は上書きされる。

```json
{
  "env": { "AWS_CA_BUNDLE": "/path/to/ca.pem" },
  "permissions": { "allow": ["Bash(ssh some-bastion:*)"] }
}
```

## 日々の運用

- 設定はホームで普通に編集してよい。リンクなので、そのままリポジトリの差分になる
- 合成ファイル（`~/.claude/settings.json` など）をホームで変えたとき、`~/.claude/hooks` などに新しく作ったとき、ツールがリンクを普通のファイルに置き換えたときは、`./import.sh` で取り込む。差分を 1 件ずつ見せて確認する
- 自作スキルとそのエージェントは claude-skills で管理する（このリポジトリには置かない）
- `links.txt` に行を足したら `home-manager switch --impure`（fish では `hms`）
- Homebrew で入れたもの・やめたものは `Brewfile` に書く。書いたものだけが新しい PC に入る。最小構成にも要るものは `Brewfile.minimal` に書く
- 最小構成にも入れる設定は、`links.txt` の行末に `@minimal` を付ける。CLI は `core.nix` に書く

### Claude Code のアカウントをディレクトリで切り替える

主プロファイル `~/.claude` には PC で既定に使うアカウントでログインし、別のアカウントは追加プロファイル `~/.claude-<名前>` に分ける。

1. ローカル設定 `claude-profiles` に名前を書き、`hms` と `./setup.sh` を実行する（リンク・`settings.json`・自作スキルが入る）。ファイルが無い PC で `~/.claude-personal` を使い続けるなら、`personal` も書く（ファイルがあると、書いた名前だけを使う）。既にある `~/.claude-<名前>/settings.json` は、合成したものと違えば `~/.local/state/dotfiles/backup/<日時>/` に退避されるので、残したい設定は `claude-settings-<名前>.json` に移す
2. そのアカウントを使うディレクトリに `.envrc` を置き、`direnv allow` する。上の階層の `.envrc` も読むなら `source_up` を先に書く

   ```sh
   source_up
   export CLAUDE_CONFIG_DIR="$HOME/.claude-<名前>"
   ```

3. そのディレクトリで `claude` を起動してログインする

direnv はシェルで移動したときだけ効く。ターミナル以外から起動した Claude Code は主プロファイルを使う。
