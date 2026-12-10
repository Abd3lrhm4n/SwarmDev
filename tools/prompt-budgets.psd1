@{
    # Token ceilings for the fixed prompt text each agent and skill carries.
    #
    # These are the *fixed* cost of the system: an agent's whole .agent.md becomes
    # its system prompt on every invocation, and is resent on every turn that agent
    # takes. A 2,000-token implementer running 11 turns across 3 slices pays its
    # instructions ~33 times. Trimming a prompt is therefore worth more than most
    # behavioural tuning, and growth needs to be deliberate rather than incidental.
    #
    # Values are a ratchet: set a little above today's size so the suite fails on
    # drift, and lowered on purpose whenever a prompt is actually slimmed down.
    # orchestrator, planner, and implementer were cut from ~5,100-5,500 to ~2,000:
    # rationale lives in docs/, only the rules ship in the prompt.

    CharsPerToken = 4.0

    Agents = @{
        # +100 on 2026-12-08 for the browser-check section.
        'implementer'           = 2200
        'orchestrator'          = 2000
        'planner'               = 1900
        'unit-test-runner'      = 3900
        'Averroes'              = 3600
        'feature-documentation' = 4200
        'pr-reviewer'           = 2700
    }

    # Applied to any agent not named above, and to every skills/*/SKILL.md.
    DefaultAgent = 5000
    DefaultSkill = 2600
    # Prompts under platforms/<target>/.
    DefaultNative = 1000
}
