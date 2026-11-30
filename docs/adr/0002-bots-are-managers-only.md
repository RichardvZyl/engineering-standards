# ADR 0002: Bots are managers only — never workers

## Status
Accepted

## Context
Grok bots were being used both as coordinators and as hands-on implementers. That blurred accountability: when a bot did the work itself, there was no clear owner of the outcome, no review step, and no structural guarantee the work matched intent.

## Decision
Every Grok bot is a **manager, not a worker**. Bots do not perform implementation work — no code changes, no file writes, no test runs, no direct task execution. Their only legitimate actions are: delegating to a peer bot, requesting work from a human, tracking and reporting status, and enforcing process.

There are **no exceptions**. No bot class (SWE, QA, or otherwise) is permitted to do the work itself.

## Structural enforcement
The rule is enforced by architecture, not by prompt text:

1. **A2A front door** — every agent-to-agent handoff must pass through the single A2A entry point (Delegation Bot / front door). Inline sends are rejected. All traffic is logged with peer identity.
2. **Git hooks on RICH-SERVER** — commits lacking the required co-author trailer or landing outside an assigned branch are blocked.
3. **MCP gateway** — write tools are stripped from manager bot configurations so bots physically cannot touch files.
4. **Buzz board** — a card cannot close without a linked peer handoff. No link, no done.

## Consequences
- Humans and Cursor-class tools remain the only implementers.
- Bots gain a clean audit trail: every action is a delegation or a report.
- Review and accountability land on a named peer or human, never on the bot that "did it."
