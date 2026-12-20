#!/bin/sh
# grilling 系スキルの質問ラウンドを、本文ではなく AskUserQuestion で出させる。
# スキル本文の書式見本（❓ Q1 … ➡️）は具体的で、ASKING.md の一般則だけでは負けることがある。
# 第三者スキルは編集しない方針なので、スキルではなくフックで差し込む。
#
# PostToolUse(Skill): スキルを読み込んだ直後の 1 巡目に効かせる。
# UserPromptSubmit : 2 巡目以降はスキルを読み直さないため、セッションで grilling 系を読み込んでいて、
#                    直前の応答の本文に質問ラウンド（❓ **Q1** …）を書いていたときだけ、同じ指示を差し込む。
#                    AskUserQuestion への答えは UserPromptSubmit を起こさないので、正しく聞けている間は動かない。
#                    本文に書いてしまったラウンドへの答えだけが対象で、grilling を終えた後の依頼には差し込まない。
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
      # 直前の応答（本流の assistant の最後の本文）に、grilling の書式のラウンドがあるか。
      # 読むのは末尾 3000 行だけ（全体は数百 MB になる）。そこに本文が無ければ差し込まない。書きかけの行は fromjson? で飛ばす
      last=$(tail -n 3000 "$transcript" | jq -Rn '
        [inputs | fromjson? | select(.type == "assistant" and (.isSidechain | not))
          | .message.content[]? | select(.type == "text") | .text] | last // ""')
      printf '%s' "$last" | grep -q '❓ \*\*Q[0-9]' || exit 0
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
