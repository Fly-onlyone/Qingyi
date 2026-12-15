#!/usr/bin/env node
// PreToolUse guard: refuse a commit, tag, merge or pull request whose text carries
// Claude's co-author trailer or a "Generated with Claude Code" line. The attribution
// setting only stops Claude Code from adding these lines itself; a model can still write
// them from habit, or into a subagent's brief, and the subagent then obeys.
import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";

const MARKS = [/co-authored-by:\s*claude\b/i, /noreply@anthropic\.com/i, /generated with \[?claude code/i];
const ARG = String.raw`(?:"[^"]*"|'[^']*'|\S+)`;
const GIT_WRITE = new RegExp(String.raw`\bgit(?:\s+(?:-[cC]\s+${ARG}|--?[\w-]+(?:=${ARG})?))*\s+(?:commit|commit-tree|merge|tag|notes)\b`);
const GH_WRITE = /\bgh\s+(?:pr|release)\s+(?:create|edit|merge)\b/;
const FILE_ARG = new RegExp(String.raw`(?:^|\s)(?:-F|--file|--body-file|--notes-file)(?:\s+|=)(${ARG})`, "g");
const MCP_WRITE = /^mcp__.*github.*__(?:create_pull_request|update_pull_request|merge_pull_request|create_or_update_file|push_files|delete_file)$/;

let input;
try {
  input = JSON.parse(readFileSync(0, "utf8"));
} catch {
  process.exit(0);
}
const tool = input.tool_name ?? "";
const args = input.tool_input ?? {};

let text;
if (MCP_WRITE.test(tool)) {
  text = JSON.stringify(args);
} else if (typeof args.command === "string" && (GIT_WRITE.test(args.command) || GH_WRITE.test(args.command))) {
  text = args.command;
  for (const match of args.command.matchAll(FILE_ARG)) {
    const path = match[1].replace(/^["']|["']$/g, "");
    if (path === "-") continue;
    try {
      const full = resolve(input.cwd ?? process.cwd(), path);
      if (existsSync(full)) text += "\n" + readFileSync(full, "utf8");
    } catch {
      // An unreadable message file is git's problem, not this guard's.
    }
  }
} else {
  process.exit(0);
}

if (MARKS.some((mark) => mark.test(text))) {
  process.stdout.write(
    JSON.stringify({
      hookSpecificOutput: {
        hookEventName: "PreToolUse",
        permissionDecision: "deny",
        permissionDecisionReason:
          "Blocked by qingyi: this commit, tag or pull request text carries Claude's co-author trailer or a " +
          "'Generated with Claude Code' line. Attribution is off on purpose. Remove those lines (and from any " +
          "brief you give a subagent), then run it again.",
      },
    }),
  );
}
process.exit(0);
