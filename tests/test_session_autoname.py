"""session-autoname.py のテスト。実行: python3 -m unittest discover tests

実物の claude の代わりに、決めた出力を返す偽の claude を PATH に置く。
テスト名の ID は仕様（.scratch/session-autoname/spec.md）の番号。
"""

import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HOOK = Path(
    os.environ.get("AUTONAME_HOOK")
    or Path(__file__).resolve().parent.parent / ".claude/hooks/session-autoname.py"
)
GOOD = "対象: pfr\n作業: 承認の自動化"
GOOD_NAME = "pfr： 承認の自動化"


class HookTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.calls = self.root / "calls"
        self.transcript = self.root / "t.jsonl"
        self.transcript.write_text("")
        self.state = self.root / "state/claude-session-autoname"
        self.model(GOOD)

    def model(self, output, sleep=0, code=0):
        fake = self.root / "claude"
        fake.write_text(
            f"#!{sys.executable}\n"
            "import sys, time\n"
            "text = sys.stdin.read()\n"
            f"open({str(self.calls)!r}, 'a').write(text + '\\0')\n"
            f"time.sleep({sleep})\nprint({output!r})\nsys.exit({code})\n"
        )
        fake.chmod(0o755)

    def record(self, **record):
        with self.transcript.open("a") as f:
            f.write(json.dumps(record, ensure_ascii=False) + "\n")

    def raw(self, text, entrypoint="cli"):
        env = {
            **os.environ,
            "PATH": f"{self.root}:/usr/bin:/bin",
            "XDG_STATE_HOME": str(self.root / "state"),
            "CLAUDE_CODE_ENTRYPOINT": entrypoint,
        }
        return subprocess.run(
            [sys.executable, str(HOOK)], input=text, capture_output=True, text=True, env=env
        )

    def send(self, prompt="承認を自動にしたい", title=None, sid="s1", **kw):
        event = kw.pop("event", "UserPromptSubmit")
        payload = {"hook_event_name": event, "session_id": sid, "cwd": "/w/pfr"}
        payload["transcript_path"] = str(self.transcript)
        if event == "UserPromptSubmit":
            payload["prompt"] = prompt
        if title:
            payload["session_title"] = title
        done = self.raw(json.dumps(payload), **kw)
        self.assertEqual((done.returncode, done.stderr), (0, ""))
        if not done.stdout:
            return None
        return json.loads(done.stdout)["hookSpecificOutput"]["sessionTitle"]

    def requests(self):
        return self.calls.read_text().split("\0")[:-1] if self.calls.exists() else []

    def wait(self, condition):
        deadline = time.time() + 5
        while time.time() < deadline:
            if condition():
                return
            time.sleep(0.02)
        self.fail("裏の生成が終わらない")

    def next_ready(self, sid="s1"):
        return (self.state / f"{sid}.next").exists()

    def quiet(self):
        time.sleep(0.4)
        return self.requests()

    def test_R2_T5_最初の送信で名前が付く(self):
        self.assertEqual(self.send(), GOOD_NAME)

    def test_R3_R4_T2_T3_裏で作った名前を次の送信で付ける(self):
        self.send()
        self.model("対象: pfr\n作業: 権限の見直し", sleep=0.5)
        started = time.time()
        self.assertIsNone(self.send(title=GOOD_NAME))
        self.assertLess(time.time() - started, 0.45)
        self.wait(self.next_ready)
        self.assertEqual(self.send(title=GOOD_NAME), "pfr： 権限の見直し")

    def test_R4_再開したときも裏で作った名前を付ける(self):
        self.send()
        self.model("対象: pfr\n作業: 権限の見直し")
        self.send(title=GOOD_NAME)
        self.wait(self.next_ready)
        self.assertEqual(self.send(title=GOOD_NAME, event="SessionStart"), "pfr： 権限の見直し")

    def test_R5_主題が同じなら今の名前を残す(self):
        self.send()
        self.model("KEEP")
        self.send(title=GOOD_NAME)
        self.wait(lambda: len(self.requests()) == 2)
        self.quiet()
        self.assertIn(GOOD_NAME, self.requests()[1])
        self.assertFalse(self.next_ready())
        self.assertIsNone(self.send(title=GOOD_NAME))

    def test_R6_T1_手で付けた名前は変えない(self):
        self.send()
        self.send(title=GOOD_NAME)
        self.wait(self.next_ready)
        for _ in range(2):
            self.assertIsNone(self.send(title="自分で付けた名前"))
        self.assertEqual(len(self.quiet()), 2)

    def test_R7_T6_失敗したら以後は待たない(self):
        self.model(GOOD, code=1)
        self.assertIsNone(self.send())
        self.model(GOOD, sleep=0.5)
        started = time.time()
        self.assertIsNone(self.send())
        self.assertLess(time.time() - started, 0.45)

    def test_R7_8秒を超えたら打ち切る(self):
        self.model(GOOD, sleep=12)
        started = time.time()
        self.assertIsNone(self.send())
        self.assertLess(time.time() - started, 9.5)

    def test_R8_失敗したら本体の名前を付ける(self):
        self.model("", code=1)
        self.record(type="ai-title", aiTitle="本体の名前")
        self.assertEqual(self.send(), "本体の名前")

    def test_R8_T7_本体の名前は自動の名前として扱う(self):
        self.record(type="ai-title", aiTitle="grill-me policy")
        self.assertEqual(self.send(prompt="/grill-me"), "grill-me policy")
        self.send(title="grill-me policy")
        self.wait(self.next_ready)
        self.assertEqual(self.send(title="grill-me policy"), GOOD_NAME)

    def test_R1_R9_形に合わない出力は捨てる(self):
        for output in (
            "承認を自動にしました",
            "対象: pfr\n作業: approval policy",
            "対象: pfr\n作業: " + "あ" * 30,
            "対象: \n作業: 承認",
        ):
            with self.subTest(output):
                self.model(output)
                self.assertIsNone(self.send(sid=f"s{abs(hash(output))}"))

    def test_R9_長すぎる名前は1回だけ縮めさせる(self):
        self.model("対象: pfr\n作業: " + "あ" * 30)
        self.assertIsNone(self.send(prompt="/ship"))
        self.assertIsNone(self.send())
        self.wait(lambda: len(self.requests()) >= 2)
        self.assertNotIn("<too_long>", self.requests()[0])
        self.assertIn("<too_long>", self.requests()[1])

    def test_R5_本体の名前には残す選択肢を渡さない(self):
        self.record(type="ai-title", aiTitle="approval policy")
        self.send(title="approval policy")
        self.wait(self.next_ready)
        self.assertNotIn("<current_name>", self.requests()[0])

    def test_R10_SDK_では生成しない(self):
        self.assertIsNone(self.send(entrypoint="sdk-cli"))
        self.assertEqual(self.quiet(), [])

    def test_R11_clear_で引き継いだ自動の名前は作り直す(self):
        self.send()
        self.model("対象: eden\n作業: 画像の整理")
        self.assertIsNone(self.send(title=GOOD_NAME, sid="s2"))
        self.wait(lambda: self.next_ready("s2"))
        self.assertEqual(self.send(title=GOOD_NAME, sid="s2"), "eden： 画像の整理")

    def test_R12_壊れた入力と状態で止まらない(self):
        for text in ("", "[]", "{", '{"hook_event_name":"UserPromptSubmit"}'):
            done = self.raw(text)
            self.assertEqual((done.returncode, done.stdout, done.stderr), (0, "", ""))
        self.state.mkdir(parents=True)
        (self.state / "s1.json").write_text("{")
        self.assertEqual(self.send(), GOOD_NAME)

    def test_R13_T4_材料が無ければ生成しない(self):
        self.assertIsNone(self.send(prompt="/ship"))
        self.assertIsNone(self.send(prompt="<task-notification>x</task-notification>"))
        self.assertEqual(self.quiet(), [])

    def test_材料からスキル名を除きパスは残す(self):
        self.send(prompt="/grill-me 承認を自動に")
        self.send(prompt="/Users/me/a.md を読んで", sid="s2")
        first, second = self.requests()
        self.assertNotIn("grill-me", first)
        self.assertIn("承認を自動に", first)
        self.assertIn("/Users/me/a.md を読んで", second)

    def test_契約_transcript_を変えない(self):
        self.record(type="user", message={"content": "依頼"})
        before = self.transcript.read_bytes()
        self.send()
        self.assertEqual(self.transcript.read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
