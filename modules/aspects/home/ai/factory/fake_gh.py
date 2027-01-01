#!/usr/bin/env python3
"""Stand-in for `gh` in test_factory.py: only the calls factory.py makes.

State lives in the JSON file $FAKE_GH_STATE: user, labels, issues, prs.
Any other call exits 1.
"""

import json
import os
import sys

URL = "https://github.com/test/repo"


def opts(args):
    """Split `--flag value` pairs from positionals; repeated flags accumulate."""
    pos, flags, i = [], {}, 0
    while i < len(args):
        a = args[i]
        if a.startswith("--"):
            if a == "--force":
                flags[a] = [True]
                i += 1
                continue
            flags.setdefault(a, []).append(args[i + 1])
            i += 2
        else:
            pos.append(a)
            i += 1
    return pos, {k: v[-1] for k, v in flags.items()}, flags


def body(flags):
    path = flags["--body-file"]
    return sys.stdin.read() if path == "-" else open(path).read()


def tick(state):
    state["clock"] = state.get("clock", 0) + 1
    return f"2026-01-01T00:{state['clock'] // 60:02d}:{state['clock'] % 60:02d}Z"


def issue_json(issue):
    return {
        "number": issue["number"],
        "title": issue["title"],
        "url": f"{URL}/issues/{issue['number']}",
        "state": issue["state"],
        "author": {"login": issue["author"]},
        "body": issue["body"],
        "comments": [
            {"author": {"login": c["author"]}, "body": c["body"], "createdAt": c["createdAt"]}
            for c in issue["comments"]
        ],
        "labels": [{"name": n} for n in issue["labels"]],
    }


def handle(state, argv):
    cmd, pos, flag, _ = argv[:2], *opts(argv[2:])
    if cmd == ["api", "user"]:
        return state["user"]
    if cmd == ["repo", "view"]:
        return "main"
    if cmd == ["label", "create"]:
        state["labels"][pos[0]] = {"color": flag["--color"], "description": flag["--description"]}
        return ""
    if cmd == ["issue", "view"]:
        return json.dumps(issue_json(state["issues"][pos[0]]))
    if cmd == ["issue", "list"]:
        return json.dumps([
            {"number": i["number"], "title": i["title"]}
            for i in state["issues"].values()
            if i["state"] == "OPEN" and flag["--label"] in i["labels"]
        ])
    if cmd == ["issue", "comment"]:
        state["issues"][pos[0]]["comments"].append(
            {"author": state["user"], "body": body(flag), "createdAt": tick(state)}
        )
        return ""
    if cmd == ["issue", "edit"]:
        labels = state["issues"][pos[0]]["labels"]
        if "--remove-label" in flag:
            labels.remove(flag["--remove-label"])
        if "--add-label" in flag:
            labels.append(flag["--add-label"])
        return ""
    if cmd == ["pr", "view"]:
        return json.dumps({"state": state["prs"][pos[0]]["state"]})
    if cmd == ["pr", "list"]:
        return json.dumps([
            {"number": p["number"], "url": p["url"]}
            for p in state["prs"].values()
            if p["head"] == flag["--head"] and p["state"] == "OPEN"
        ])
    if cmd == ["pr", "create"]:
        n = len(state["prs"]) + 100
        url = f"{URL}/pull/{n}"
        state["prs"][str(n)] = {
            "number": n, "url": url, "state": "OPEN", "base": flag["--base"],
            "head": flag["--head"], "title": flag["--title"], "body": body(flag),
        }
        return url
    if cmd == ["pr", "edit"]:
        pr = state["prs"][pos[0]]
        pr.update(title=flag["--title"], body=body(flag))
        return ""
    if cmd == ["pr", "close"]:
        state["prs"][pos[0]]["state"] = "CLOSED"
        return ""
    raise KeyError


def main():
    path = os.environ["FAKE_GH_STATE"]
    with open(path) as f:
        state = json.load(f)
    try:
        result = handle(state, sys.argv[1:])
    except (KeyError, IndexError, ValueError):
        print(f"fake gh: unsupported call: {sys.argv[1:]}", file=sys.stderr)
        return 1
    with open(path, "w") as f:
        json.dump(state, f, indent=2)
    if result:
        print(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())
