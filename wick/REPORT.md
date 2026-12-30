# wick fire report

Run window: 21:25:59 → 21:39:28 (13.5 min wall) · 20 tool calls · 0 subagent dispatches · 37 model turns

## Subagents

| # | type | brief | latency |
|---|---|---|---|
| — | none (orchestrator did everything) | | |

## Tokens by model (main agent)

| model | in | out | cache read | cache write | est. API-rate $ |
|---|---|---|---|---|---|
| claude-opus-4-6 | 61 | 122.1k | 3626.0k | 452.9k | $23.09 |

**Total est. API-rate spend: $23.09** (reference only — subscription auth bills your plan, not this figure; on the programmatic credit lane this approximates real draw)

## Tool latency profile

| tool | calls | total | mean |
|---|---|---|---|
| WebSearch | 4 | 23s | 5.7s |
| Bash | 5 | 8s | 1.6s |
| mcp__claude-artifacts__publish_files | 2 | 3s | 1.7s |
| mcp__claude-artifacts__guide | 2 | 1s | 0.3s |
| Edit | 5 | 0s | 0.1s |
| Write | 1 | 0s | 0.1s |
| ToolSearch | 1 | 0s | 0.1s |

_Latencies from FIFO Pre/Post pairing — approximate when calls interleave._
