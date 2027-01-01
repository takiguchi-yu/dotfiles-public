## PR で進めるリポジトリでは、編集の前に worktree を作る

最初の編集の前に、上から見て最初に当たった行で場所を決める。変更の規模は問わない（1 行の修正でも同じ）。

| 状況 | 作業する場所 |
| --- | --- |
| ユーザーが場所を指示した | 指示のとおり |
| リポジトリ側に worktree の規定がある | その規定に従う |
| 既に worktree の中にいる | そのまま |
| 変えるのが `.claude/` 配下だけ | 元の場所 |
| PR で進めるリポジトリでない | 元の場所 |
| 元の場所にある途中の作業の続き | 元の場所 |
| 上のどれでもない | worktree |

- worktree の中: `git rev-parse --absolute-git-dir` の出力に `/.git/worktrees/` を含む
- PR で進めるリポジトリ: origin のデフォルトブランチの直近 30 コミットに、件名が `Merge pull request #` で始まるか `(#番号)` で終わるものが 1 件以上ある
- 途中の作業: 未コミットの変更があるか、デフォルト以外のブランチにいる。続きか別件か分からなければ聞く

### 作り方

1. 下の「片付け」を、そのリポジトリに対して行う
2. `git fetch origin` の後、元の場所のルートで `git worktree add --no-track -b feature/<名前> .claude/worktrees/feature+<名前> origin/<デフォルトブランチ>` を実行する
3. `EnterWorktree` の `path` に絶対パスを渡して移る。移れなければ、絶対パスを指定して作業する

- ブランチ名: リポジトリの規約に従う。無ければ `<名前>` はチケットキーか英語の短い名前。フォルダ名は `/` を `+` に変える。`EnterWorktree` の `name` で作るとブランチ名が `worktree-` で始まるので、先に git で作る
- push: `git push -u origin <ブランチ名>` と明示する
- git が無視するファイル: 動作確認に要るときだけ用意し、ファイル名を報告に書く
  - `.env`・`.env.local`・`.env.*.local`: 権限設定が `cp` も拒否するので、`! cp -p <元の絶対パス> <worktree の絶対パス>` の実行をユーザーに頼む
  - ほか: 中身を表示せず `cp -p` で写す

### 片付け

時機は、マージを見届けたときと、新しく作る前。対象は `.claude/worktrees/` の中だけ。次をすべて満たすものを、聞かずに消して報告する。

- マージ済み。次のどちらかで確かめる
  - PR でマージした: `gh pr list --head <ブランチ名> --state merged --json headRefOid` の値が、worktree の HEAD と一致する
  - 手元でマージした: `git merge-base --is-ancestor <ブランチ名> origin/<デフォルトブランチ>` が成功し、`git reflog show <ブランチ名>` が 2 行以上ある（1 行なら、作ったばかりでまだコミットが無い）
- `git status --porcelain` の出力が空
- ロックされておらず、`lsof -a -d cwd -Fn` にそのパスが無い

自分が中にいれば `ExitWorktree` の `keep` で出てから、`git worktree remove <パス>` と `git branch -D <ブランチ名>` を実行する。`--force` が要るものと、条件を確かめられないものは残す。

完了条件: 表で worktree に当たる作業の変更が、元の場所に 0 件。報告に、作った worktree のパスとブランチ名、消したものが書かれている。
