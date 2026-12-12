# Handoff: orchestrator and local implementer

This folder is how work moves between two agents:
- The **orchestrator** is Claude. It plans, designs and reviews.
- The **implementer** is a local coding model. It writes the code and tests, one packet at a time.

The split exists to save the orchestrator's tokens. Reading code, writing code and iterating on failing tests happen locally. The orchestrator only sees packets, reports and diffs.

| File | What it is |
|---|---|
| `QUEUE.md` | The ordered list of next steps, with the status of each packet. Start here. |
| `CHEATSHEET.md` | The project rules and GDScript idioms in about two pages. The implementer reads it before every packet. |
| `packets/Pnn_<slug>.md` | One unit of work. Self-contained: it inlines the APIs it needs. |
| `reports/Pnn.md` | The implementer's report for a packet (template below). |

## Roles
| Orchestrator (Claude) | Implementer (local model) |
|---|---|
| Picks the next task from `QUEUE.md` | Takes exactly one packet |
| Makes the design decisions and writes them into the packet | Follows the packet's decisions. Doesn't redesign. |
| Writes the packets, sized to fit a ~32k-token context | Reads `CHEATSHEET.md`, the packet, and only the files the packet lists |
| Reviews the diff and the report, and checks screenshots | Writes the code and tests, then runs test and lint until both are green |
| Writes the card's "Notes for next agent", updates `docs/*.md`, merges | Drafts notes in the report. Doesn't edit `docs/` except where the packet says. |
| Brings GATE tasks and open questions to the user | Stops and reports when blocked |

## Lifecycle of a packet
1. The orchestrator writes `packets/Pnn_<slug>.md` and marks it `ready` in `QUEUE.md`.
2. The implementer:
   - checks out the packet's branch. There is one branch per task card (`task/<ID>-<slug>`), and every packet of that card goes on it in order.
   - sets the card to `Status: in-progress` with the branch name, on the card's first packet only.
3. The implementer builds in this order: tests first, then code. It keeps going until all three hold:
   - `tools/test.ps1` exits 0
   - `tools/lint.ps1` is clean
   - every acceptance check in the packet passes
4. The implementer commits in small steps, with messages like `M1-17: dock transfer with fractional accumulator`.
5. The implementer writes `reports/Pnn.md` and stops. It doesn't merge, and it doesn't start the next packet.
6. The orchestrator reviews `git diff main...<branch>` and the report. Then it either:
   - writes a follow-up packet (`Pnn-fix1`), or
   - finalizes the card notes and merges.

## Stop rules for the implementer
Stop, write the report with a **Blocked** section, and don't guess, when:
- the packet's design doesn't work against the real code (an API differs, a test proves the design wrong)
- the same failure survives three different fix attempts
- you would need to change a file the packet marks as off-limits, or a `src/core/` contract
- a design question touches the economy, a pillar or a locked decision (`docs/DECISIONS.md`)

## Packet template
```markdown
# Pnn · <card ID> · <title>
Branch: task/<ID>-<slug> · Card: docs/tasks/<file>.md#<ID> · Size: S/M/L

## Goal
One paragraph: what exists when this packet is done.

## Read (only these)
- path:lines: why

## Decisions already made
Numbered and binding. These are the orchestrator's calls on every gap.

## Build
Files to create or change, each with the API it must have (signatures inline).

## Tests to write first
Test file, then the test names and what each asserts.

## Don't touch
Files and areas that are off-limits.

## Done when
- [ ] test.ps1 green, lint.ps1 clean
- [ ] <packet-specific checks>
```

## Report template (`reports/Pnn.md`)
```markdown
# Report Pnn
Branch: ... · Commits: <first>..<last> · Result: done | blocked | partial

## Changed files
path: one line on what changed

## Test and lint
Last lines of out/logs/test.log (the totals) and of out/logs/lint.log.

## Deviations from the packet
Every place you did something other than what the packet said, and why.

## Draft notes for next agent
Bullets the orchestrator can polish into the card: what exists, APIs, gotchas.

## Blocked / questions
(only if any)
```

## Running the implementer
The local runtime and harness are not chosen yet. Whatever runs the model needs:
- file read and write, and shell access in this repo
- an instruction to read `CLAUDE.md`, `docs/handoff/CHEATSHEET.md` and the packet file, then follow the packet
- a non-interactive mode, so the orchestrator can start a packet from its own shell and read only the report afterwards

Examples of such modes: `opencode run`, `aider --message-file`, or Claude Code pointed at a local endpoint.
