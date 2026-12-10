#!/bin/sh
# grilling 系スキルの質問ラウンドを、本文ではなく AskUserQuestion で出させる。
# スキル本文の書式見本（❓ Q1 … ➡️）は具体的で、ASKING.md の一般則だけでは負けることがある。
# 第三者スキルは編集しない方針なので、スキルではなくフックで差し込む。
#
# PostToolUse(Skill): スキルを読み込んだ直後の 1 巡目に効かせる。
# UserPromptSubmit : 2 巡目以降はスキルを読み直さないため、セッションで grilling 系を
#                    読み込んでいれば、利用者が答えるたびに同じ指示を差し込む。
input=$(cat)
event=$(printf '%s' "$input" | jq -r '.hook_event_name // empty')

case "$event" in
  PostToolUse)
    skill=$(printf '%s' "$input" | jq -r '.tool_input.skill // empty')
    case "${skill##*:}" in
      grilling|grill-me|grill-with-docs) ;;
      *) exit 0 ;;
    esac
    ;;
  UserPromptSubmit)
    # 今回のプロンプトで /grilling などを打った場合（Skill ツールを経ないので PostToolUse は動かない）
    prompt=$(printf '%s' "$input" | jq -r '.prompt // empty')
    if printf '%s' "$prompt" | LC_ALL=C grep -qE '^/([a-z0-9_-]+:)?(grilling|grill-me|grill-with-docs)([[:space:]]|$)'; then
      :
    else
      transcript=$(printf '%s' "$input" | jq -r '.transcript_path // empty')
      [ -f "$transcript" ] || exit 0
      # Skill ツール経由の呼び出し（"skill":"[plugin:]grilling"）と、スラッシュコマンドの記録
      # （"content":"<command-message>[plugin:]grilling</command-message>）の両方を見る。
      # どちらも JSON のキーと値の区切り（":"）を生のまま含めて探す。会話の本文やツールの出力に同じ文字列が
      # 書かれた場合は \":\" にエスケープされるため当たらない（このフックを話題にしたセッションで誤爆しない）。
      re='"skill":"([a-z0-9_-]+:)?(grilling|grill-me|grill-with-docs)"|":"<command-message>([a-z0-9_-]+:)?(grilling|grill-me|grill-with-docs)</command-message>'
      # 262MB のトランスクリプトで rg は約 0.1 秒。macOS の /usr/bin/grep は正規表現 1 本でも約 2 秒かかる。
      if command -v rg >/dev/null 2>&1; then
        rg -q -e "$re" "$transcript" || exit 0
      else
        LC_ALL=C grep -qE "$re" "$transcript" || exit 0
      fi
    fi
    ;;
  *) exit 0 ;;
esac

jq -n --arg ev "$event" '{hookSpecificOutput: {hookEventName: $ev, additionalContext: "grilling 系スキルの質問ラウンドを続けているなら、本文に ❓ Q1 … ➡️ の形で書かず、必ず AskUserQuestion で出す（ASKING.md「スキルのフォーマット指定より AskUserQuestion を優先する」）。写し方: 質問番号とタイトル→header（例: Q1 方針）、背景と質問本文→question、推奨回答→options の先頭でラベル末尾に (推奨)、根拠→description。1 回の呼び出しは最大 4 問。フロンティアが 5 問以上なら、上流の 4 問を先に聞き、回答を得てから残りを続けて聞く。本文には推奨の理由の要約だけを置く。grilling を終えていればこの指示は無視してよい。"}}'
