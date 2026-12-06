# fvdd-skill

> Language-agnostic agent skill for **Formal-Verification-Driven Design (FVDD / VGD / PDD)** — turn stateful, concurrent, distributed, storage, and security-critical codebases into verification-friendly architectures backed by an orthogonal, risk-tiered verification matrix.

`verification-driven-design` is a portable skill for Antigravity, Claude Code, Codex, and Cursor. It guides agents through:

1. Surfacing implicit state machines & CALM coordination boundaries,
2. Structuring repositories around **Verification Rings** (`spec / core / ports / shell / verify`, Sans-I/O deterministic core + Persist-Before-Effect shell),
3. Building a **6-slot orthogonal, risk-tiered verification matrix** with zero redundant tool overlap,
4. Enforcing **anti-vacuity dual verification** (every proof/gate must catch a deliberately injected bug), and
5. Locking structural lints and PR implicit-state radars into CI.

Language-agnostic methodology with concrete tooling mappings for **Rust, Go, TypeScript, Python, Java/JVM, and C/C++**.

## Install

```bash
npx skills add https://github.com/hrhrng/fvdd-skill
```

Single skill by install name:

```bash
npx skills add https://github.com/hrhrng/fvdd-skill --skill "verification-driven-design"
```

### Manual / Antigravity Global Install

```bash
git clone https://github.com/hrhrng/fvdd-skill.git
cp -r fvdd-skill/skills/verification-driven-design ~/.gemini/config/skills/
```

Or drop `skills/verification-driven-design/` into your repository's `.agents/skills/` directory to share with your team.

## What's in the box

| Skill | Install name | What it covers |
| :--- | :--- | :--- |
| **verification-driven-design** | `verification-driven-design` | Full 5-phase FVDD runbook: implicit state audit, scope & tailoring guardrails, Sans-I/O deterministic core + Persist-Before-Effect shell, 6-slot orthogonal verification matrix, anti-vacuity dual verification, CI gates, and exit checklist. |

### Progressive-disclosure layout

- **`skills/verification-driven-design/SKILL.md`** — concise trunk workflow, tailoring guardrails, non-negotiables, and validation checklist.
- **`skills/verification-driven-design/references/project-structure.md`** — complete 5-ring repository topology, dependency DAG rules, 5-file FSM anatomy (`state / input / effect / transition / invariants`), Outbox+CAS shell protocol, `spec/invariants.md` template, sizing tiers, 4-step Strangler Fig migration from DDD/layered codebases, and structure anti-patterns.
- **`skills/verification-driven-design/references/tooling.md`** — 6-slot language ecosystem mapping (Rust, Go, TypeScript, Python, Java/JVM, C/C++) and anti-overlap pruning rules.

## Scope & Tailoring

- **Full methodology**: cloud infrastructure / sandbox control planes, storage engines, distributed schedulers/consensus, auth/security gateways, ledgers/quotas.
- **Lightweight subset**: standard backend services (pure state core + boundary types + property tests; skip TLA+/Lean 4).
- **Not recommended**: fast-pivoting MVPs, one-off scripts, pure presentation UIs.

## License

MIT — see [`LICENSE`](LICENSE).
