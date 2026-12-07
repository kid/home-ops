// The omp counterpart of Rex's SessionStart hook: Rex has none for omp, so
// this runs the same command once per main session and appends its output
// to the system prompt of every turn (stable text, so the prompt cache holds).
import type { ExtensionAPI } from "@oh-my-pi/pi-coding-agent";

export default function rex(pi: ExtensionAPI) {
  let context = "";

  pi.on("session_start", async (_event, ctx) => {
    if (ctx.agent.kind === "sub") return;
    const { stdout } = await pi.exec(
      "/bin/sh",
      ["-c", "rex __internal session-start --agent omp 2>/dev/null || true"],
      { timeout: 5000 },
    );
    context = stdout.trim();
  });

  pi.on("before_agent_start", (event) => (context ? { systemPrompt: [...event.systemPrompt, context] } : undefined));
}
