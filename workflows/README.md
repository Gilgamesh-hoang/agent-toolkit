# Workflows

Workflow scripts orchestrate multiple subagents deterministically (see
Claude Code's `Workflow` tool). This is the least portable artifact type in
this repo — only a harness with that kind of orchestration engine can run
one as-is, and today that means Claude Code.

One script per file, `<name>.js`, starting with the required
`export const meta = { name, description, phases? }` block. Register it in
`registry.json` with `"type": "workflow"`, `"portable": false` and
`"harness": ["claude-code"]`.

No example shipped yet — add one when this repo has its first real
multi-agent workflow worth sharing, instead of a fabricated one.
