---
name: status-report
description: Summarise where the project stands for the owner: what shipped recently,
  what is unverified, and which decisions are waiting on them. Use when
  the owner says status or asks what's open.
---

## Procedure

1. Read recent history (`git log` since the owner's last check) for shipped versions.
2. Collect unverified items from commit evidence (anything marked not verified).
3. Collect open decisions: "proposal, awaiting owner review" in [Design](../../../docs/DESIGN.md), open questions in [Dev Ideas](../../../docs/DEV_IDEAS.md), and questions asked but not answered.
4. Report in three short lists: shipped, unverified, waiting on you.

## Project conventions

- Statuses and prerequisites live in [Features](../../../docs/FEATURES.md); playable outcomes in [Milestones](../../../docs/MILESTONES.md).

## Tools

- `git log`, the docs above
