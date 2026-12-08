## 手順が 3 つ以上ある作業は、タスクリストで進み具合を見せる

着手する前に TaskCreate で手順を一覧にし、TaskUpdate で状態を進める。一覧は入力欄の上に固定で出るので（`Ctrl+T` で開閉）、ユーザーは会話をさかのぼらずに今どこまで進んだかを追える。

- **対象**: 手順が 3 つ以上ある作業。一問一答や、1〜2 手順で終わる作業では作らない
- **項目**: 終わったかを判定できる単位にし、短い動詞句で書く（例:「テストと実データで確かめる」）
- **状態**: 着手した項目は `in_progress`、終えた項目はすぐ `completed` にする。`in_progress` は同時に 1 件まで
- **作り直し**: 途中で手順が増えた・減ったときは、一覧も直す
- **道具の読み込み**: TaskCreate・TaskUpdate が名前だけで読み込まれていないときは、ToolSearch で読み込んでから使う

道具が無いセッション（`CLAUDE_CODE_ENABLE_TODO_TOOLS=1` が効いていない、など）では、この規定は飛ばす。新しいモデルでは道具が既定で外されるため、`~/.claude/settings.json` の `env` で有効にしている（<https://code.claude.com/docs/en/tools-reference.md#task-tool-availability>）。
