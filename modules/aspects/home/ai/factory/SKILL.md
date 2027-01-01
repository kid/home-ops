---
name: factory
description: Run the software factory, which turns a GitHub repository's issues labelled `factory` into reviewed PRs through agents running in Rex. Use when the user asks to run the factory (`run`, `run <issue>`), asks about a factory job, or gives feedback on one.
---

# Software factory

The `omp-factory` command drives every job: GitHub, worktrees, the agents, the gate, pushing and the PR. It starts each agent as an omp session in a Rex block beside this one and closes the block when the agent's output is valid. Below, `factory` means `omp-factory`, run from the root of a checkout of the repository. The first time in a repository, run `factory init` to create the label.

This session only starts `factory` and talks to the user. Never write code, specs or reviews yourself, don't check or redo the agents' work (the reviewers and the user do), never edit `job.json` or an agent's output file, and never work around a refusal from `factory` (it prints `factory: <why>`): report it to the user.

## `run` and `run <n>`

Run `factory run` (every labelled issue) or `factory run <n>` (that issue only) as a background job without a time limit: it returns only when no job has anything left to do, and the gate can build for a long time. It prints one line per step, prefixed with the issue number; report steps the user would care about (a PR opened, a question asked, a job stuck) as they come, in one line each. When it returns, relay its closing summary: the PRs waiting for review, the questions waiting for answers, and the stuck jobs with their reason.

Before `run <n>` on an issue without the `factory` label, read the issue and ask the user before adding the label (`gh issue edit <n> --add-label factory`).

The user can watch and steer each agent in its Rex block. If `factory run` stops early, the agents keep running in Rex, and running it again follows them instead of starting new ones.

## Anything else

- Questions about a job: answer from `factory status <n>` and the files in its job folder. Each agent's session is in the job folder's `sessions/<agent name>/`.
- Answers to a job's questions (in `needs-info`): pipe the user's words verbatim to `factory answer <n>` on stdin, then `factory run <n>`. The answer stays in the job folder.
- Feedback on a job (in `pr` or `stuck`): pipe the user's words verbatim to `factory feedback <n>` on stdin, then `factory run <n>`.
- "Address my PR comments": fetch the operator's own comments on the job's PR (`gh pr view <pr> --comments`, `gh api repos/{owner}/{repo}/pulls/<pr>/comments`), and pass them verbatim to `factory feedback <n>` the same way. Never pass other people's comments.
- Drop a job: pipe the reason to `factory reject <n>`.
- A new feature request: `gh issue create --label factory --title <title> --body <the user's words>`, then `run` that issue.

Never post the user's words on GitHub (no issue or PR comments on their behalf; only a new issue they ask for), never merge a PR, and never deploy or apply anything to real infrastructure. The user reviews and merges every PR.
