# wick fire report

Run window: 05:36:00 → 19:18:32 (33942.5 min wall) · 119 tool calls · 0 subagent dispatches · 173 model turns

## Subagents

| # | type | brief | latency |
|---|---|---|---|
| — | none (orchestrator did everything) | | |

## Tokens by model (main agent)

| model | in | out | cache read | cache write | est. API-rate $ |
|---|---|---|---|---|---|
| claude-fable-5-1 | 5.2k | 579.3k | 32532.5k | 1834.6k | $126.72 |

**Total est. API-rate spend: $126.72** (reference only — subscription auth bills your plan, not this figure; on the programmatic credit lane this approximates real draw)

## Tool latency profile

| tool | calls | total | mean |
|---|---|---|---|
| Bash | 101 | 8142663s | 80620.4s |
| Agent | 1 | 41s | 40.8s |
| WebFetch | 1 | 8s | 8.2s |
| Read | 10 | 1s | 0.1s |
| SubagentHandback | 1 | 1s | 0.6s |
| mcp__claude-code-remote__list_computer_folders | 1 | 0s | 0.4s |
| Grep | 3 | 0s | 0.1s |
| ToolSearch | 1 | 0s | 0.0s |

_Latencies from FIFO Pre/Post pairing — approximate when calls interleave._
