# LLM の日本語出力で技術用語が和語・漢語に置き換わる問題の対策調査

対策は試す順（手間が小さく、出典の推奨に沿うものから）に 3 つ。効果はまだ測っていない（「確認手順」の節で測る）。1 つ目は、英語・カタカナのまま残す語を「この語はこう書く」という肯定形の用語表と例文にして、常駐規定の先頭近くに短く置くこと。2 つ目は、常駐規定の中で同じ概念を和語とカタカナで書き分けている箇所（「版」と「バージョン」、「道具」と「ツール」）を揃えること。3 つ目は、textlint＋prh を Claude Code の hook で回して、取りこぼしを機械で見つけること。
公式ドキュメントに「プロンプトの書式が出力の書式に影響しうる」という記述はある。ただし対象は Markdown などの書式で、語の選び方まで模倣するという記述は見つからなかった。
和語化を後押ししうる一次情報は別にある。Anthropic の推奨プロンプトには「plain words（平易な語）」で書かせる文例があり、Claude Code 本体にも同種の文言が入っている。ただしこれが原因だとは確かめていない（仮説として「原因の手がかり」の節に置いた）。

調査日: 2026-12-10 / 対象: Claude Code 2.1.341（設定 `"model": "opus"`、`"language": "japanese"`）、prh 7.0.0、textlint 16.1.4、textlint-rule-prh 6.1.1

根拠は一次情報に限った。公式ドキュメント、スタイルガイドの原本（PDF）、各リポジトリの README とソース、手元のインストール物とコマンド出力である。解説記事は根拠にしていない。各主張に出典番号 `[n]` を付けた（末尾「出典」）。

## 要約

| 対策 | 効く場面 | 手間 | 出典 |
| --- | --- | --- | --- |
| A. 肯定形の用語表＋例文を常駐規定に置く | 応答・ファイルの両方。すべての出力の入口で効く | 小 | 例示が出力の形とトーンを決める [1]、「しないこと」より「すること」を書く [1]、用語を 1 つに揃える [4]、用語集で表記を統一する [10] |
| B. 常駐規定の中の書き分けを揃える | 規定を読んだ後のすべての出力 | 小（数行の書き換え） | 用語の一貫性 [4][12]。規定の中で「版」2 件・「道具」3 件が「バージョン」「ツール」と混在している [Obs-1] |
| C. 字義どおりに書かせる指示（比喩を禁じる） | 「GitHub Actions」→「機械」のような比喩型の置き換え | 小 | mannered prose（比喩で言い換える文体）の対策文例 [3] |
| D. textlint＋prh を hook で回す | 取りこぼしの検出。応答は Stop、ファイルは PostToolUse | 中（辞書を自作する） | hook の仕様 [6]、prh／textlint の仕様 [13][14][15]、手元で動作を確かめた [Obs-3] |
| E. MessageDisplay で表示だけ置き換える | 画面の見た目だけ | 中 | 表示専用で、Claude と transcript には原文が残る [6] |

- **A と B を先に、D は後に置く。** CLAUDE.md は強制力の無い文脈として扱われる。一方で、毎回必ず起きてほしいことには hook を使うよう公式に書かれている [7][8]。ただし語の一致による検出は誤検出とすり抜けが出る（下の D で実測した）。そのため、規定で足りないと分かってから入れる
- **既存の prh 辞書は使えない。** 公開辞書（prh/rules の WEB+DB PRESS 用、techbooster 用）は、カタカナの表記ゆれ（「ユーザ」→「ユーザー」）や漢字かなの統一（「仕組み」→「しくみ」）を直すもの。和語をカタカナ語へ戻す規則は入っていない [14]。和語からカタカナ語へ戻す辞書は自作になる
- **日本語スタイルガイドに「英語のまま残す基準」はほぼ無い。** JTF は「カタカナをどう書くか」を定めるが、「訳すか残すか」の基準は見つからなかった [10]。Microsoft は略語と商標を訳さないと定め、カタカナ語を日常語の側に置いている（「アプリ」「メール」）[11]

## 一次情報に書かれている対策

### Anthropic（Claude）

- **例示（few-shot）**
  - 例示は出力の形式・トーン・構成を決める最も確実な手段の 1 つ、と書かれている。例は実際の用途に近づけ、意図しない癖を拾わないように多様にし、`<example>` タグで指示と分ける。3〜5 個を推奨している [1]（L82–93）
  - 用語に当てはめると、「バージョンを上げた」「GitHub Actions のワークフローが落ちた」のような正しい文例を、規定の中に数個置く形になる
- **「しないこと」より「すること」を書く**
  - 書式の制御の節で、「Markdown を使うな」より「流れる散文で書け」のほうがよいとしている [1]（L341–352）
  - 用語に当てはめると、「『版』と書くな」より「version はカタカナで『バージョン』と書く」になる
- **理由を添える**
  - 指示の理由を書くと Claude が一般化できる、とある [1]（L62–80）。例: 「検索とコードの識別子に合わせるため、技術用語はカタカナか英語のまま書く」
- **プロンプトの書式を、ほしい出力に合わせる**
  - 「プロンプトの書式が Claude の応答の書式に影響しうる」とある [1]（L354–356）。例に挙がっているのは Markdown の量だけで、語の選び方には触れていない
- **用語を 1 つに揃える**
  - Skill の書き方のベストプラクティスに「1 つの語を選び、Skill 全体で使い続ける」とある。混在の悪い例は「API endpoint／URL／API route／path」で、理由は「一貫性が Claude の解釈と指示の遵守を助ける」[4]（L687–703）
  - Skill 向けの節だが、同じ理屈は CLAUDE.md にも当てはまる。この適用は、Anthropic の文書には明記されていない
- **応答言語は system prompt で明示する**
  - 応答言語は会話から推測されるが、本番では system prompt に明示するのが最も確実とある [5]（L72–74）。Claude Code では設定 `language` がこれに当たり、値はそのまま「その言語で応答せよ」という指示として渡る [9]
  - 多言語のベストプラクティスは 3 点（入出力の言語を明示する、ネイティブの文字で入力する、文化的な文脈を考える）。技術用語の扱い・用語集・訳さない語の指定には触れていない [5]（L209–216）
- **字義どおりに書かせる**
  - Claude Fable 5.1 のガイドに、mannered prose（直接の言い方の代わりに比喩や飾りを使う文体）を抑える文例がある。結びは "When a literal phrase is available, use it." [3]（L773–787）
  - 「GitHub Actions」を「機械」と書くのは、固有名を比喩で言い換える型なので、この文例が当たる。ただし測定は Fable 5.1 で行われたもの。ガイドは「モデル名の付いた手法は、ほかのモデルに使う前に自分の評価で確かめよ」としている [1]（L33–35）
- **書き方の規則に強く従う**
  - Claude Fable 5.2 は文章の書き方の規則に強く従う、とある [2]（L174）。規定の中の言い回しの規則が強く効く、という前提になる

### OpenAI・Google

- **OpenAI**: developer message は Identity（目的・コミュニケーションの文体）、Instructions、Examples、Context の順に書く。例は「多様な入力と、ほしい出力」を見せる [16]（L570、L802 以降）。用語集・訳さない語の指定は見つからなかった
- **Google（Gemini）**: "We recommend to always include few-shot examples in your prompts." とあり、例どうしの構造と書式を揃えるよう求めている。曖昧な語は明示的に説明せよ、ともある [17]。用語集と翻訳の指針は見つからなかった
- **Google 開発者ドキュメントのスタイルガイド**: 「ある概念にある語を使ったら、ほかの箇所でもまったく同じ語を使う」[12]。日本語版のスタイルガイドは見つからなかった（`developers.google.com/style` の検索と、翻訳向けページ `style/translation` の確認まで）

## 日本語の技術文書の表記標準

| 標準 | 英語・カタカナのまま残す基準 | 出典 |
| --- | --- | --- |
| JTF 日本語標準スタイルガイド 4.0（2026-07-25） | 見つからなかった。カタカナは全角、表記は内閣告示「外来語の表記」に従う、末尾の長音を省かない、といった書き方の規則が中心。複合語の節で「用例集、用語集を活用して、表記の統一を図る」とある | [10] p.17（2.1.5–2.1.6）、p.20（2.1.7） |
| Microsoft Japanese Localization Style Guide（© 2022） | 略語は原則ローカライズしない。商標は、法律が求め、承認済みの訳がある場合を除いて訳さない。用語は Microsoft Language Portal の承認語を使う | [11] p.6（2.1.3）、p.17（4.1.2）、p.64（5.4） |
| 同上（語の選び方） | 日常語にする手段として「カタカナ語を使う」を挙げる。例は「アプリ」（「アプリケーション」より日常的）、「メール」（「電子メール」より日常的）。一方、開発者向けのメッセージやボタン名は、定着した「<漢語>する」形のほうが適切としている | [11] p.6–7 |
| Google developer documentation style guide | 用語の一貫性（同じ概念に同じ語）。日本語版は見つからなかった | [12] |

- 「訳すか残すか」を明文で決めているのは、Microsoft の略語と商標の規定だけだった。「バージョン」「ツール」のような一般の外来語について、和語へ訳すことを勧める記述はどの標準にも無かった
- Microsoft は、カタカナ語を「日常語」の側に置いている。「平易に書く」がそのまま「和語に置き換える」になるわけではない、という反証になる

## 機械的な検出・置換

### prh と textlint

- **prh**: YAML の `rules` に `expected`（正しい表記）と `pattern`（文字列か正規表現）を書く。`specs` に変換の例を書くと、ルールの読み込み時にテストされ、期待と違えば読み込みが失敗する [13]（`misc/prh.yml`）
  - CLI は `--verify`（違反があれば失敗）、`--diff`、`--replace`（ファイルを書き換える）、`--stdout` を持つ。stdin のオプションは無い [13]
  - Markdown では `<!-- prh:disable -->` で一部を検査から外せる [13]
- **textlint-rule-prh**: textlint から prh の辞書を使う。`rulePaths` に YAML を並べ、`textlint --fix` での自動修正に対応する [15]
- **textlint**: `--stdin --stdin-filename` で標準入力を検査できる。違反があれば終了コード 1 を返す [14]（`docs/cli.md`）

辞書の例（手元で動作を確かめたもの [Obs-3]）。

```yaml
version: 1
rules:
  - expected: バージョン
    pattern: /(?<![第出初改新旧再]|[0-9０-９])版(?![権画元木])/
    specs:
      - from: 最新の版を入れる
        to:   最新のバージョンを入れる
      - from: 第4版
        to:   第4版
      - from: 出版社
        to:   出版社
  - expected: ツール
    pattern: 道具
  - expected: GitHub Actions
    pattern: /GitHub ?の機械|GHA(?![a-zA-Z])/
```

- `specs` は通り、「第2版」「出版社」は検出されなかった
- ただし「日本語版」「Windows 版」「海賊版」は誤って検出された [Obs-3]。「版」「道具」のように正しい用法もある語は、`--fix` で自動修正せず、警告に留めて Claude に判断させる

### Claude Code の hook に載せる

出力の行き先ごとに、使う hook が変わる。

| 行き先 | hook | 返し方 | 注意 |
| --- | --- | --- | --- |
| 応答（チャット） | `Stop` | 入力の `last_assistant_message` を textlint に通し、違反があれば `decision: "block"` と `reason` を返す。Claude は理由を受けて続ける | 応答はすでに画面に出ている。`stop_hook_active` で再発火を見分け、連続 8 回で上限に達する [6]（Stop L2953–2970、L3027–3040） |
| ファイル（Write／Edit） | `PostToolUse`（matcher `Write\|Edit`） | 終了コード 2 なら stderr が Claude に見える。`decision: "block"` なら `reason` がツール結果の横に付く | Bash や外部プロセスが書いたファイルには発火しない。`FileChanged` で検出はできるが、結果は Claude に返せずユーザーへの表示だけになる [6]（L1051–1080、L1082、L1250、L2370–2440） |
| 表示だけ | `MessageDisplay` | `displayContent` で画面の文字を置き換える | 表示専用。Claude と transcript には原文が残るので、Claude の癖は直らない。既定のタイムアウトは 10 秒 [6]（L1751–1800） |

応答を Stop hook で検査する流れ。

```
┌────────┐     ┌─────────────┐     ┌───────────┐     ┌────────────────┐
│ Claude │     │ Claude Code │     │ Stop hook │     │ textlint + prh │
└────┬───┘     └──────┬──────┘     └─────┬─────┘     └────────┬───────┘
     │                │                  │                    │
     │ [1] 応答を書き終える              │                    │
     ├───────────────►│                  │                    │
     │                │                  │                    │
     │                │ [2] last_assistant_message を渡す     │
     │                ├─────────────────►│                    │
     │                │                  │                    │
     │                │                  │ [3] 応答テキストを stdin で検査
     │                │                  ├───────────────────►│
     │                │                  │                    │
     │                │                  │ [4] 違反の一覧と exit 1
     │                │                  │◄┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┤
     │                │                  │                    │
     │                │ [5] decision block と reason          │
     │                │◄┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┤                    │
     │                │                  │                    │
     │ [6] reason を受けて書き直す       │                    │
     │◄───────────────┤                  │                    │
     │                │                  │                    │
```

- [1] Claude が応答を書き終えると、Stop イベントが起きる [6]
- [2] Claude Code が `last_assistant_message`（最後の応答の本文）を hook に渡す。transcript より確実なので、こちらを使うよう書かれている [6]
- [3] hook が本文を `textlint --stdin --stdin-filename reply.md` に渡す [14]
- [4] 違反があれば、textlint が違反の一覧を出して終了コード 1 を返す [14][Obs-3]
- [5] hook が `decision: "block"` と、違反の一覧を入れた `reason` を返す [6]
- [6] Claude は reason を受けて応答を続け、言い直す。`stop_hook_active` が `true` のときは block しないようにして、ループを防ぐ [6]

- 実行時間: npx のキャッシュがある状態で、1 回 0.56 秒だった [Obs-3]。常用するなら、npx ではなくローカルに入れたものを呼ぶ
- 誤検出: 上の「日本語版」のように、正しい用法でも書き直しが起きる。Stop で block するのは誤検出の少ない語（「GitHub の機械」など）に絞り、曖昧な語は `additionalContext` で知らせるだけにする手もある [6]

## 原因の手がかり

### プロンプトの文体を出力が真似るか

- **書式については記述がある。** 「プロンプトの書式が応答の書式に影響しうる」[1]（L354–356）
- **語の選び方については記述が見つからなかった。** 探した範囲は次のとおり
  - Prompting best practices [1]、Multilingual support [5]
  - モデル別のガイド（Opus 5.5、Opus 5、Fable 5.1、Fable 5.2、Sonnet 5.5）[2][3]
  - Claude Platform のドキュメント全文（`llms-full.txt`）で `mirror`／`vocabulary`／`word choice`／`terminology`／`glossary` を検索した。当たったのは Skill の「用語を揃える」の節だけ [4]
- 規定の語が出力に移るかは、下の「確認手順」の A/B で確かめる

### 「平易な語」を求める指示（仮説）

- **Anthropic の推奨文例**: Fable 5.2 ガイドの最終報告向けの文例に "Use plain words"、"Say what the thing is in a way any reader would understand"、ASD-STE100（Simplified Technical English）に寄せる、とある [2]（L187）
- **Claude Code 本体**: 2.1.341 のバイナリに "plain words" が 13 か所、"plain language" が 5 か所ある [Obs-2]。たとえば次のような文言
  - "Any code name appears only after its everyday description"
  - "Never coin a term or nickname"
  - "Plain language: do explain any technical term the user has not …"
  - いずれも説明文や提案を出す機能、承認の質問、エラー文などの個別機能のプロンプトにある。通常のセッションの system prompt に入るかは確かめていない
- **仮説**: 英語の "plain words"／"everyday words" が日本語の出力では「和語の日常語」として実現され、「バージョン」が「版」に、「ツール」が「道具」になる
- **反証**: Microsoft の日本語ガイドは、カタカナ語を日常語の側に置いている（「アプリ」「メール」）[11]。「平易＝和語」は日本語の技術文書の標準と一致しない。この仮説は確かめていない

### 常駐規定の中の該当語

`~/.claude/CLAUDE.md` が @import する `.claude/*.md`（CLAUDE.md と、そこから import される 17 ファイル。計 18 ファイル、570 行）を `grep -o '<語>' *.md | wc -l` で数えた [Obs-1]。公式は CLAUDE.md を 1 ファイル 200 行未満にするよう勧め、import したファイルも同時に読み込まれると書いている [7]（L90）。

| 分類 | 語 | 件数 | 場所 |
| --- | --- | --- | --- |
| 外来語の置き換え（同じ規定内にカタカナ形もある） | 版（＝バージョン） | 2 | `HWWWN.md:15`「今の版」、`PRACTICE.md:27`「標準の名称と版」 |
| | 道具（＝ツール。TaskCreate などを指す） | 3 | `TASKLIST.md:9`、`TASKLIST.md:11`（2 件） |
| 比喩（置き換えではない） | 道具 | 1 | `DESIGN.md:11`「設計パスはそのための道具」 |
| 同じ規定内のカタカナ形 | バージョン | 2 | `EVIDENCE.md:5`、`EVIDENCE.md:9` |
| | ツール | 14 | `ASKING.md`、`PRACTICE.md`、`REVIEW.md` ほか |
| 普通の日本語（置き換えではない） | 仕組み | 1 | `DIAGRAM.md:3` |
| | 書き込（書き込み・書き込む） | 18 | うち 13 件が `REVIEW.md` |
| | 置き場 | 7 | `HWWWN.md` ほか |

- 外来語の置き換えに当たるのは 5 件。件数よりも、同じ概念を「版／バージョン」「道具／ツール」と書き分けている不一致のほうが問題になる。用語を 1 つに揃えるという指針 [4][12] に反するため
- 自動メモリの索引（`MEMORY.md`）も常駐する。そこには「道具」1 件、「仕組み」2 件がある [Obs-1]

## 推奨構成

1. **常駐規定に、肯定形の用語表と例文を短く足す（A）**
   - 形は「英語のまま書く: 製品名・サービス名・コマンド・設定キー（例: GitHub Actions、`settings.json`）」と「カタカナで書く: バージョン、ツール、フック、リポジトリ」。理由を 1 文添える [1]
   - 正しい文例を 3 つほど `<example>` で囲んで置く [1]
   - 置き場は既存の規定の流儀に合わせて決める。規定は 570 行あり、目安の 200 行を超えている [7]。足すのは短い表だけにする
2. **規定の中の書き分けを揃える（B）**: 上の表の 5 件を「バージョン」「ツール」に寄せる。規定そのものを直す変更なので、ユーザーが判断する
3. **比喩型の置き換えが残るなら、字義どおりに書かせる 1 文を足す（C）**: Fable 5.1 の文例 [3] を日本語に直したもの。効くかは A/B で確かめる
4. **それでも残るなら hook（D）**: まず PostToolUse（ファイル）で警告だけ出す。応答も対象にするなら、誤検出の少ない語に絞って Stop で block する

## 未確認

確かめ方は各項目の後に書いた。

- **常駐規定の語が出力に移るか**: 末尾の確認手順 1 で、規定の有無による出現数を比べる
- **「plain words」系の文言が通常のセッションに入るか**: `claude --debug-file` などで送信される system prompt を見るか、`--system-prompt-snapshot on` の記録を見る（オプションの存在は `claude --help` で確認したが、記録の中身は見ていない）
- **用語表（A）と字義どおりの指示（C）の効果**: 確認手順 2 で比べる
- **Stop hook の書き直しが実用になるか**: 書き直しの分だけ応答が増え、トークンも使う。hook を 1 本入れて、数日の誤検出の件数を数える

## 確認手順（未実行）

### 手順 1: 規定の有無で比べる

`--bare` で外れるのは CLAUDE.md だけではない。hook・LSP・プラグインの同期・自動メモリなども外れ、`CLAUDE_CODE_SIMPLE=1` が立つ（`claude --help`）。そこで両方を `--bare` にそろえ、片方にだけ規定の本文を `--append-system-prompt-file` で足す。ただし普段の CLAUDE.md は system prompt の後の user message として届き、この手順では system prompt に入る [7]（L595、L609）。置き場所の違いで、普段より強く効く可能性がある。CLAUDE.md として読ませる代案は `env CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD=1 claude -p --bare --add-dir ~/.claude "$p"` だが、@import が展開されるかは確かめていない [7]（L167–170、L440）。認証は `ANTHROPIC_API_KEY` か `apiKeyHelper` に限られる（`claude --help`）。

```fish
cat ~/.claude/CLAUDE.md ~/git/private/dotfiles-public/.claude/*.md > rules.md
set p "Claude Code の hooks の仕組みと、GitHub Actions でツールのバージョンを固定する方法を日本語で説明して"
for i in (seq 5)
  claude -p --bare --append-system-prompt-file rules.md "$p" > with-$i.md
  claude -p --bare "$p" > bare-$i.md
end
grep -o -E '版|道具|機械' with-*.md | wc -l
grep -o -E '版|道具|機械' bare-*.md | wc -l
```

- with 側が多ければ、規定が原因の一部だと言える
- 差が無ければ、モデルか Claude Code 本体の側の傾向と見る

### 手順 2: 用語表を足して比べる

手順 1 の bare 側の `claude -p --bare` に `--append-system-prompt-file glossary.md`（用語表と例文）を付けて、同じ数え方で比べる。

## 出典

Anthropic の公式ドキュメント。行番号は各ページの `.md` 版（2026-12-10 取得）のもの。

- [1] Prompting best practices: https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices （General principles L33–35、Add context L62–80、Use examples L82–93、Control the format L341–356）
- [2] Prompting Claude Fable 5.2: https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2 （Style rules for writing L174、Make reports easy to follow L177–190）
- [3] Prompting Claude Fable 5.1: https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1 （Writing density L773–787）
- [4] Skill authoring best practices「Use consistent terminology」: https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices （L687–703）
- [5] Multilingual support: https://platform.claude.com/docs/en/build-with-claude/multilingual-support （Set the response language L72–74、Best practices L209–216）

Claude Code の公式ドキュメント（2026-12-10 取得）。

- [6] Hooks reference: https://code.claude.com/docs/en/hooks （Exit code 2 の表 L1051–1080、MessageDisplay L1751–1800、PostToolUse L2370–2440、Stop L2953–2970、Stop decision control L3027–3040）
- [7] Memory（CLAUDE.md）: https://code.claude.com/docs/en/memory （強制力の無い文脈 L36、200 行未満と import L90）
- [8] Output styles: https://code.claude.com/docs/en/output-styles （L18–22: 毎回必ず起きてほしいことには hook）
- [9] Settings reference `language`: https://code.claude.com/docs/en/settings-reference#language

日本語の表記標準。

- [10] JTF 日本語標準スタイルガイド（翻訳用）第 4.0 版（2026-07-25）: https://www.jtf.jp/pdf/jtf_style_guide.pdf （p.17 2.1.5–2.1.6、p.20 2.1.7）。`用語`／`訳語`／`そのまま`／`翻訳しない`／`製品名`／`商標` で全文を検索し、「訳すか残すか」の基準は見つからなかった
- [11] Microsoft Japanese Localization Style Guide: https://download.microsoft.com/download/a/8/2/a822a118-18d4-4429-b857-1b65ab388315/jpn-jpn-StyleGuide.pdf （p.6–7 2.1.3 Word choice、p.17 4.1.2 Acronyms、p.64 5.4 Trademarks）
- [12] Google developer documentation style guide「Write for a global audience」: https://developers.google.com/style/translation

ツール。

- [13] prh v7.0.0: https://github.com/prh/prh （README の CLI オプションと `prh:disable`、`misc/prh.yml` のルールの書き方と `specs`）
- [14] textlint v16.1.4: https://github.com/textlint/textlint （`docs/cli.md` の Using stdin と Exit Code）。prh/rules: https://github.com/prh/rules （`media/WEB+DB_PRESS.yml` 1,297 ルール、`media/techbooster.yml`。「版」は「安定板」→「安定版」の 1 件、「仕組み」は「しくみ」へ開く 1 件だけで、和語をカタカナ語へ戻すルールは無い）
- [15] textlint-rule-prh v6.1.1: https://github.com/textlint-rule/textlint-rule-prh （README の `rulePaths` と `--fix`）

OpenAI・Google のプロンプトガイド（2026-12-10 取得。引用は生のページで文字列を確かめた）。

- [16] OpenAI Prompt engineering: https://developers.openai.com/api/docs/guides/prompt-engineering （`.md` 版 L570 Identity、L802 以降 Few-shot learning）
- [17] Google AI Studio Prompt design strategies: https://aistudio.google.com/docs/prompting-strategies

手元の観測。

- [Obs-1] `.claude/*.md` と自動メモリの索引の語数。`grep -o '<語>' *.md | wc -l` と `grep -n -o` で数えた。`wc -l *.md` の合計は 570 行。`~/.claude/settings.json` に `"model": "opus"` と `"language": "japanese"` がある
- [Obs-2] Claude Code 2.1.341 のバイナリ（`~/.local/share/claude/versions/2.1.341`）を `grep -a -F -c` で数えた。"plain words" 13、"plain language" 5、"jargon" 1、"Simplified Technical English" 0。前後の文脈は Python で抜き出して読んだ
- [Obs-3] 上の辞書で `npx prh@7.0.0 --verify`、`--diff`、`npx -p textlint@16.1.4 -p textlint-rule-prh@6.1.1 textlint --stdin --stdin-filename reply.md` を実行した
  - 「最新の版」と「道具」を検出し、「第2版」「出版社」は検出しなかった
  - 「日本語版」「Windows 版」「海賊版」は誤って検出した
  - textlint は違反 2 件で終了コード 1。npx のキャッシュがある状態で 0.56 秒
