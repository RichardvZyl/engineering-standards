# ADR 0002: Agents are managers only — no implementation exceptions

## Status
Accepted

## Cost to reverse
Costly — changing who may perform work changes accountability, delegation, and the controls
that consuming repositories apply to agent instructions.

## Context
An agent acting as both coordinator and implementer blurs accountability: there is no clear
owner of the outcome, no independent review step, and no reliable guarantee that the work
matches the request. The rule was relayed via a cleaned-up prompt and confirmed by Richard
directly in t697u at 22:19 Africa/Johannesburg (SAST) on 30 November 2026. Richard later
confirmed that there are no exceptions, including design/frontend roles, on 4 December 2026
at 13:34 Africa/Johannesburg (SAST).

## Options considered

| Option | Benefit | Cost or risk | Cost to reverse |
|---|---|---|---|
| Allow agents to implement within role-specific boundaries | Fewer handoffs for small tasks | Role boundaries create exceptions and weaken accountability | Costly |
| Make every agent a manager/router/orchestrator that delegates implementation | Clear ownership and review; consistent instructions across roles | Requires peer or human implementation capacity and a handoff | Costly |
| Leave the decision undocumented | No immediate process change | The rule is absent from consuming repositories and can drift | Costly once instructions diverge |

## Decision
No agent does real work itself. Every agent, with no exceptions (including engineering, QA,
IT/admin, MCP, A2A-maintenance, and design/frontend roles), acts as a manager, router or
orchestrator and delegates all implementation to peers through the A2A front door. Agents'
instructions must match. Agents must not message Richard while he is away or after 23:00 SAST.

The A2A front door is the estate's single agent-to-agent entry point. This rule is stated in
the vendored [standard 00](../../standards/00-response-and-collaboration.md#agents-manage-and-route-work);
standard 17.1 requires rules to live in files the work is checked against.

## Consequences
- Agents delegate implementation to peers through the front door or request it from a human;
  they do not implement, test, or make file changes themselves.
- Agent instructions must consistently express this rule, without role or tool-class exceptions.
- Implementations and review remain attributable to the peer or human who performs the work.
- The rule can constrain throughput when no peer or human is available.
