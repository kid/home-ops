#!/usr/bin/env python3
"""Stand-in for `rex` in test_factory.py: only the calls factory.py makes.

It also plays the agents: `run` writes the output file the prompt names and
an idle omp session, `send --submit /exit` ends the block, and any other
submitted text is taken as a refusal and answered with a valid file.

State lives in the JSON file $FAKE_REX_STATE: sessions {id: label} and
blocks {id: {...}}. $FAKE_REX_INVALID lists output file names whose first
version is invalid; $FAKE_REX_SURFACES is intake's SURFACES. Any other call
exits 1.
"""

import json
import os
import re
import subprocess
import sys
from pathlib import Path


def output(name, valid):
    if not valid:
        return "garbage\n"
    surfaces = os.environ.get("FAKE_REX_SURFACES", "none")
    if name == "intake.md":
        return f"DECISION: ACCEPT\nSURFACES: {surfaces}\nRESCOPED: no\nCHECK: true\n\n## Scope\n\nDo it.\n"
    if name == "spec.md":
        return "# feat(test): do it\n\n## Acceptance criteria\n\n- done\n"
    if name == "build.md":
        return "STATUS: READY\n\n## Summary\n\n- did it\n\n## For the human\n\nNone.\n"
    return "VERDICT: PASS\n\n## Findings\n\nNone.\n"


def play(block, valid):
    path = Path(re.search(r"^Write exactly this file: (.+)$", block["cmd"][-1], re.M)[1])
    if path.name == "build.md" and valid:
        cwd = block["cwd"]
        Path(cwd, "change.txt").write_text(f"{block['label']}\n")
        subprocess.run(["git", "add", "change.txt"], cwd=cwd, check=True, capture_output=True)
        subprocess.run(["git", "commit", "-m", "change"], cwd=cwd, check=True, capture_output=True)
    path.write_text(output(path.name, valid))
    sessions = Path(block["cmd"][block["cmd"].index("--session-dir") + 1])
    with open(sessions / "session.jsonl", "a") as f:
        for role, stop in (("user", None), ("assistant", "stop")):
            f.write(json.dumps({"type": "message", "message": {"role": role, "stopReason": stop}}) + "\n")


def flags(args):
    out, i = {}, 0
    while i < len(args) and args[i] != "--":
        if args[i].startswith("--") and "=" in args[i]:
            k, v = args[i].split("=", 1)
            out[k] = v
        elif args[i] in ("--json", "--submit"):
            out[args[i]] = True
        elif args[i].startswith("-"):
            out[args[i]] = args[i + 1]
            i += 1
        else:
            out.setdefault("_", []).append(args[i])
        i += 1
    return out, args[i + 1:]


def handle(state, argv):
    f, rest = flags(argv[1:] if argv[0] in ("run", "new", "wait", "send") else argv[2:])
    cmd = argv[0] if argv[0] in ("run", "new", "wait", "send") else " ".join(argv[:2])
    if cmd == "block inspect":
        return json.dumps({"session_id": state["blocks"][f["_"][0]]["session"]}), 0
    if cmd == "session ls":
        return json.dumps({"sessions": [{"session_id": k, "label": v} for k, v in state["sessions"].items()]}), 0
    if cmd == "new":
        sid = f"session:{len(state['sessions'])}"
        state["sessions"][sid] = f["_"][0]
        return json.dumps({"session_id": sid}), 0
    if cmd == "run":
        bid = f"block:{len(state['blocks'])}"
        block = state["blocks"][bid] = {
            "session": f["-s"], "label": f["--label"], "cwd": f["--cwd"], "cmd": rest,
            "split": f.get("--split"), "beside": f.get("-b"), "alive": True, "sent": [],
        }
        invalid = set(filter(None, os.environ.get("FAKE_REX_INVALID", "").split(",")))
        name = Path(re.search(r"^Write exactly this file: (.+)$", rest[-1], re.M)[1]).name
        play(block, name not in invalid)
        return json.dumps({"block_ids": [bid]}), 0
    if cmd == "wait":
        block = state["blocks"].get(f["_"][0])
        if block is None:
            return "", 3
        if block["alive"]:
            print("Error: wait timed out after 200ms", file=sys.stderr)
            return "", 1
        return json.dumps({"exit_code": 0}), 0
    if cmd == "send":
        block = state["blocks"][f["-b"]]
        text = f["_"][0]
        block["sent"].append(text)
        if text == "/exit":
            block["alive"] = False
        else:
            play(block, True)
        return "", 0
    if cmd == "block close":
        state["blocks"][f["_"][0]]["alive"] = False
        return "", 0
    raise KeyError


def main():
    path = os.environ["FAKE_REX_STATE"]
    state = json.loads(Path(path).read_text()) if Path(path).exists() else {"sessions": {}, "blocks": {}}
    try:
        text, code = handle(state, sys.argv[1:])
    except (KeyError, IndexError, TypeError):
        print(f"fake rex: unsupported call: {sys.argv[1:]}", file=sys.stderr)
        return 1
    Path(path).write_text(json.dumps(state, indent=2))
    if text:
        print(text)
    return code


if __name__ == "__main__":
    sys.exit(main())
