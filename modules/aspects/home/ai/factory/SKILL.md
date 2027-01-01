---
name: factory
description: Run the software factory, which turns a GitHub repository's issues labelled `factory` into reviewed PRs through agents. Use when the user asks to run the factory (`run`, `run <issue>`), asks about a factory job, or gives feedback on one.
---

# Software factory

The `omp-factory` command owns every job's state: GitHub, worktrees, the gate, pushing and the PR. This session only starts the agents it names and calls it again. Below, `factory` means `omp-factory`, run from the root of a checkout of the repository. The first time in a repository, run `factory init` to create the label.

You are the only orchestrator. Never write code, specs or reviews yourself, don't check or redo the agents' work (the reviewers and the user do), never edit `job.json` or an agent's output file, and never work around a refusal from `factory` (it prints `factory: <why>` and exits 1): report it to the user.

## `run`

1. `factory queue` prints TSV rows `action issue stage note`.
2. For each `start` row: `factory start <n>`, then `factory next <n>`. For each `resume` row: `factory next <n>`. Ignore `hold` and `wait` rows until the end.
3. Run every `factory next` with a 3600 s timeout: the gate runs the repository's full check and can take a long time.

## `run <n>`

The same for issue `n` only; don't start other rows. If the issue doesn't have the `factory` label, ask the user before adding it (`gh issue edit <n> --add-label factory`), and read the issue first.

## Handling `factory next` output

It prints one JSON object.

- `{"action": "spawn", "agents": [...]}`: start **every** listed agent in one `task` call. For each: `agent` and `name` from the JSON, `task` = its `prompt` verbatim, with shared `context` = `Software factory job.` and `solutionSpace` = `defined by the job's files`. Jobs of different issues run independently.
- When **all** agents of a job have finished, run `factory next <n>` for that job. Never run it while one of its agents is still running: it would start duplicates. Ignore what agents say in chat; the script reads their files.
- `{"action": "wait"}` or `{"action": "done"}`: report it to the user in one line (issue, stage, message). In a full `run`, run `factory queue` again and start any new `start`/`resume` rows.

When nothing is running any more, print `factory status`, then list the PRs waiting for review, the questions waiting for answers, and the stuck jobs with their reason.

## Anything else

- Questions about a job: answer from `factory status <n>` and the files in its job folder.
- Answers to a job's questions (in `needs-info`): pipe the user's words verbatim to `factory answer <n>` on stdin, then handle `factory next <n>` as above. The answer stays in the job folder.
- Feedback on a job (in `pr` or `stuck`): pipe the user's words verbatim to `factory feedback <n>` on stdin, then handle `factory next <n>` as above.
- "Address my PR comments": fetch the operator's own comments on the job's PR (`gh pr view <pr> --comments`, `gh api repos/{owner}/{repo}/pulls/<pr>/comments`), and pass them verbatim to `factory feedback <n>` the same way. Never pass other people's comments.
- Drop a job: pipe the reason to `factory reject <n>`.
- A new feature request: `gh issue create --label factory --title <title> --body <the user's words>`, then `run` that issue.

Never post the user's words on GitHub (no issue or PR comments on their behalf; only a new issue they ask for), never merge a PR, and never deploy or apply anything to real infrastructure. The user reviews and merges every PR.
