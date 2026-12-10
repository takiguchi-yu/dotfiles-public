#!/usr/bin/env python3
"""Flag unnatural Japanese renderings of technical terms in Claude's replies.

Hooked on Stop and UserPromptSubmit. Models sometimes render loanwords as
native words: バージョン as 版, ツール as 道具, GitHub Actions as 機械. On Stop
this hook runs last_assistant_message through textlint with the prh dictionary
next to this file, shows the hits to the user (systemMessage) and saves them
for the session. On the next UserPromptSubmit it hands the saved hits to Claude
(additionalContext) and deletes them. Every hit is also appended to
detections.log in STATE_DIR (next to the per-session files), so the hits can be
counted later.

It never blocks and never returns additionalContext on Stop: both make Claude
keep going, and the dictionary has false positives, so a rewrite of every reply
would cost more than it saves. Code spans are not checked (textlint's Markdown
parser keeps them out of prh). Any failure exits quietly with code 0.
"""

import json
import os
import re
import subprocess
import sys
import tempfile
from datetime import datetime

HERE = os.path.dirname(os.path.realpath(__file__))
DICTIONARY = os.path.join(HERE, "term-lint.prh.yml")
STATE_DIR = os.path.join(
    os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "claude-term-lint"
)
LOG = os.path.join(STATE_DIR, "detections.log")
TEXTLINT = [
    "npx", "--yes",
    "-p", "textlint@16.1.4",
    "-p", "textlint-rule-prh@6.1.1",
    "textlint",
]
TIMEOUT = 8


def state_path(session_id):
    safe = re.sub(r"[^A-Za-z0-9_-]", "_", session_id or "unknown")
    return os.path.join(STATE_DIR, safe + ".txt")


def lint(text):
    """Return 'line: message' strings for each prh hit in text."""
    with tempfile.TemporaryDirectory() as tmp:
        config = os.path.join(tmp, "textlintrc.json")
        with open(config, "w", encoding="utf-8") as f:
            json.dump({"rules": {"prh": {"rulePaths": [DICTIONARY]}}}, f)
        result = subprocess.run(
            TEXTLINT + ["--config", config, "--format", "json",
                        "--stdin", "--stdin-filename", "reply.md"],
            input=text, capture_output=True, text=True, timeout=TIMEOUT, cwd=tmp,
        )
    if result.returncode not in (0, 1):
        return []
    hits = []
    for file_result in json.loads(result.stdout or "[]"):
        for m in file_result.get("messages", []):
            hits.append(f"{m.get('line')} 行目: {m.get('message')}")
    return hits


def on_stop(data):
    hits = lint(data.get("last_assistant_message") or "")
    if not hits:
        return
    os.makedirs(STATE_DIR, exist_ok=True)
    with open(state_path(data.get("session_id")), "a", encoding="utf-8") as f:
        f.write("\n".join(hits) + "\n")
    print(json.dumps(
        {"systemMessage": "term-lint: 不自然な訳語の候補\n" + "\n".join(hits)},
        ensure_ascii=False,
    ))
    stamp = datetime.now().astimezone().isoformat(timespec="seconds")
    try:
        with open(LOG, "a", encoding="utf-8") as f:
            f.writelines(f"{stamp}\t{hit}\n" for hit in hits)
    except OSError:  # the log is for counting only; never lose the warning for it
        pass


def on_prompt(data):
    path = state_path(data.get("session_id"))
    try:
        with open(path, encoding="utf-8") as f:
            hits = f.read().strip()
        os.remove(path)
    except FileNotFoundError:
        return
    if not hits:
        return
    context = (
        "直前までの応答で、技術用語を不自然な和語にした可能性がある箇所を検出しました"
        "（辞書による機械的な検出で、正しい用法も含みます）。"
        "これからの応答では、該当する語はカタカナ語・英語の表記で書いてください。"
        "直前の応答を書き直す必要はありません。\n" + hits
    )
    print(json.dumps(
        {"hookSpecificOutput": {"hookEventName": "UserPromptSubmit",
                                "additionalContext": context}},
        ensure_ascii=False,
    ))


def main():
    try:
        data = json.load(sys.stdin)
        event = data.get("hook_event_name")
        if event == "Stop":
            on_stop(data)
        elif event == "UserPromptSubmit":
            on_prompt(data)
    except Exception:  # never disturb the session
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
