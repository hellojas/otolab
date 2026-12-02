# wick fire report

Run window: 05:36:00 → 18:51:28 (33915.5 min wall) · 100 tool calls · 0 subagent dispatches · 168 model turns

## Subagents

| # | type | brief | latency |
|---|---|---|---|
| — | none (orchestrator did everything) | | |

## Tokens by model (main agent)

| model | in | out | cache read | cache write | est. API-rate $ |
|---|---|---|---|---|---|
| claude-fable-5-1 | 5.1k | 576.7k | 31372.7k | 1829.3k | $124.69 |

**Total est. API-rate spend: $124.69** (reference only — subscription auth bills your plan, not this figure; on the programmatic credit lane this approximates real draw)

## Tool latency profile

| tool | calls | total | mean |
|---|---|---|---|
| Bash | 89 | 8138348s | 91442.1s |
| Agent | 1 | 41s | 40.8s |
| WebFetch | 1 | 8s | 8.2s |
| Read | 7 | 1s | 0.1s |
| mcp__claude-code-remote__list_computer_folders | 1 | 0s | 0.4s |
| ToolSearch | 1 | 0s | 0.0s |

_Latencies from FIFO Pre/Post pairing — approximate when calls interleave._
