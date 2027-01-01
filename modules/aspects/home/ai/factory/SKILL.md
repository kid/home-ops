---
name: factory
description: Run the software factory, which turns a GitHub repository's issues labelled `factory` into reviewed PRs through Claude Code workers started with rex-pack. Use when the user asks to run the factory (`run`, `run <issue>`), asks about a factory job, or gives feedback on one.
---

# Software factory

The `omp-factory` command owns every job's state: GitHub, worktrees, the gate, pushing and the PR. It tells you which agents to start, each as an exact `rex-pack launch` command that opens a Claude Code worker in a Rex pane beside yours. Below, `factory` means `omp-factory`, run from the root of a checkout of the repository. The first time in a repository, run `factory init` to create the label.

This session must run in a Rex pane (`REX_BLOCK` is set). If it isn't, tell the user and stop.

You are the only orchestrator. Never write code, specs or reviews yourself, don't check or redo the agents' work (the reviewers and the user do), never edit `job.json`, a task file or an agent's output file, and never work around a refusal from `factory` (it prints `factory: <why>` and exits 1): report it to the user.

## `run`

1. `factory queue` prints TSV rows `action issue stage note`.
2. For each `start` row: `factory start <n>`, then `factory next <n>`. For each `resume` row: `factory next <n>`. Ignore `hold` and `wait` rows until the end.
3. Run every `factory next` with a 3600 s timeout: the gate runs the repository's full check and can take a long time.

## `run <n>`

The same for issue `n` only; don't start other rows. If the issue doesn't have the `factory` label, ask the user before adding it (`gh issue edit <n> --add-label factory`), and read the issue first.

## Handling `factory next` output

It prints one JSON object.

- `{"action": "spawn", "agents": [...]}`: run **every** agent's `command` verbatim in the shell, from the repository root. Each prints job JSON; keep its `id`. Don't add or change flags, and don't write your own brief: the command's task file is the whole task. Then wait for all of that issue's workers together: `rex-pack wait <id>... --timeout 540s`, with a shell timeout above 600 s.
  - Exit 124: still running. Wait again.
  - Exit 10: a worker needs a person (an approval or a question). Tell the user which worker and what it asks, in one line, and wait again; they answer in its pane.
  - Exit 12: a worker is waiting out a usage limit until `reset_at`. Tell the user, and wait again.
  - Exit 0 or 11: every worker has settled. Run `rex-pack result <id>` for each to close its pane; ignore the report's text: the script reads the agents' files. Then run `factory next <n>` again.
- Never run `factory next <n>` while one of that issue's workers is still running: it would start duplicates. If you lost track of them (the session restarted), find them with `rex-pack ls --all`: their labels start with `Factory<n>`.
- `{"action": "wait"}` or `{"action": "done"}`: report it to the user in one line (issue, stage, message). In a full `run`, run `factory queue` again and start any new `start`/`resume` rows.
- Jobs of different issues run independently: launch one issue's workers, then the next issue's, before waiting.

When nothing is running any more, print `factory status`, then list the PRs waiting for review, the questions waiting for answers, and the stuck jobs with their reason.

## Anything else

- Questions about a job: answer from `factory status <n>` and the files in its job folder.
- Answers to a job's questions (in `needs-info`): pipe the user's words verbatim to `factory answer <n>` on stdin, then handle `factory next <n>` as above. The answer stays in the job folder.
- Feedback on a job (in `pr` or `stuck`): pipe the user's words verbatim to `factory feedback <n>` on stdin, then handle `factory next <n>` as above.
- "Address my PR comments": fetch the operator's own comments on the job's PR (`gh pr view <pr> --comments`, `gh api repos/{owner}/{repo}/pulls/<pr>/comments`), and pass them verbatim to `factory feedback <n>` the same way. Never pass other people's comments.
- Drop a job: cancel its running workers (`rex-pack cancel <id>`), then pipe the reason to `factory reject <n>`.
- A new feature request: `gh issue create --label factory --title <title> --body <the user's words>`, then `run` that issue.

Never post the user's words on GitHub (no issue or PR comments on their behalf; only a new issue they ask for), never merge a PR, and never deploy or apply anything to real infrastructure. The user reviews and merges every PR.
