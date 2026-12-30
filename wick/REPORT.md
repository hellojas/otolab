# wick fire report

Run window: 21:25:59 → 21:45:46 (19.8 min wall) · 35 tool calls · 0 subagent dispatches · 65 model turns

## Subagents

| # | type | brief | latency |
|---|---|---|---|
| — | none (orchestrator did everything) | | |

## Tokens by model (main agent)

| model | in | out | cache read | cache write | est. API-rate $ |
|---|---|---|---|---|---|
| claude-opus-4-6 | 105 | 202.5k | 7624.6k | 530.3k | $36.57 |

**Total est. API-rate spend: $36.57** (reference only — subscription auth bills your plan, not this figure; on the programmatic credit lane this approximates real draw)

## Tool latency profile

| tool | calls | total | mean |
|---|---|---|---|
| WebSearch | 4 | 23s | 5.7s |
| mcp__claude-artifacts__publish_files | 3 | 15s | 5.1s |
| Bash | 9 | 13s | 1.5s |
| Edit | 10 | 1s | 0.1s |
| mcp__claude-artifacts__guide | 2 | 1s | 0.3s |
| Read | 5 | 0s | 0.1s |
| Write | 1 | 0s | 0.1s |
| ToolSearch | 1 | 0s | 0.1s |

_Latencies from FIFO Pre/Post pairing — approximate when calls interleave._
