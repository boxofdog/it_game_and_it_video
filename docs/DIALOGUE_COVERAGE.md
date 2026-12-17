# Dialogue coverage — developer tool specification

**Goal:** Give the owner an accurate picture of dialogue depth across villager states, including angry/hostile villagers, without maintaining a separate dialogue inventory. Build offline; no character models or playable village required. The owner writes all final dialogue.

## 1. Source of truth
- Use version-controlled dialogue data, shared with the eventual runtime. Start with a minimal format-neutral contract; do not commit to a dialogue plugin or final game-state taxonomy yet.
- Each entry has a stable ID, speaker scope (shared/personality/species/individual), conversation context or trigger, authored text or sequence, typed eligibility conditions, and selection metadata (priority/weight, optional repeat limits).
- Optional choice branches have stable IDs, text, eligibility, outcome/action references and next-node or explicit end. Count choices separately from spoken lines.
- One shared state registry defines valid values/ranges and applicability; the tool must not maintain its own independent copy. Use provisional test domains until gameplay definitions exist.
- Conditions support AND/OR/NOT, equality, membership and numeric ranges; use declarative data, not executable arbitrary code. Missing fields must not silently match.

## 2. Coverage dimensions
| Dimension | Examples (not approved categories) |
| --- | --- |
| Speaker | Personality, species, individual |
| Player relationship | Hostile, neutral, friendly, close |
| Cult affiliation / indoctrination | Nonmember, recruited, devoted |
| Other social state | Mood, anger, fear, loyalty |
| Context / event | Greeting, gift, request, refusal, broken promise |
| Additional predicates | Time, recent events, location, other villagers |

Allow additional dimensions and configurable numeric buckets without rewriting the analyzer. For numeric predicates, test boundaries and split buckets at condition thresholds, or explicitly report partial coverage. Do not assume all combinations are valid: distinguish feasible, excluded (with reason), and unknown/unmodeled. Unknown is not a passing result.

## 3. Coverage algorithm
- Enumerate configured contexts and feasible state combinations offline; expand the report only across relevant dimensions. Support filtering and a bounded/sample mode for large spaces, labeled as incomplete.
- Share one pure eligibility and candidate-selection implementation between runtime and auditor; keep it independent of scenes. Until runtime exists, test this contract against fixtures.
- For each cell report unique eligible entry IDs, unique spoken text/variants, selectable entries after runtime priority rules, state-specific entries vs generic fallback, and available choice paths. Do not multiply counts by weights, lines in a sequence, or repeated IDs.
- Count state-specific coverage by dimension as well as jointly: personality-specific text does not automatically count as relationship-specific text. Distinguish authored lines from dynamically substituted text and exact duplicates.
- Apply the same static priority/fallback rules as runtime; report cooldown/history-dependent results separately using explicit test scenarios. Do not claim a line is reachable in actual play just because it is eligible.
- Flag no selectable entries, fallback-only cells, sparse bespoke coverage, overlapping or shadowed entries, invalid conditions/references, duplicate text, missing choice destinations and choices with no eligible continuation.
- Report distinct content totals alongside per-cell counts: one general line may cover many cells without increasing the amount of authored content.

## 4. Owner-facing report
Generate a local, read-only HTML report with filterable heatmaps and a sortable table; provide JSON or CSV export for automation. Regenerate directly from source with one documented command. Generated reports are not committed.

Example slice (fictional fixture counts, not targets): personality A, greeting; each cell is selectable unique entries / entries explicitly conditioned on both displayed state dimensions.

| Indoctrination / relationship | Hostile | Neutral | Friendly |
| --- | ---: | ---: | ---: |
| Nonmember | 8 / 3 | 12 / 4 | 11 / 5 |
| Recruited | 2 / 0 | 9 / 3 | 14 / 7 |
| Devoted | N/A | 4 / 1 | 16 / 9 |

N/A requires a documented exclusion. Drill into any cell to see IDs, text, source path, relevant conditions, selection rank, fallback status and choice branches. Show why an entry is rejected for a selected state. Let the owner compare states, personalities, contexts and villagers without launching the game.

Use configurable coverage targets per context/scope (minimum selectable variants and minimum state-specific variants). Never hardcode creative quotas; unset targets show raw counts, not a false pass. Distinguish zero, fallback-only, below target, met target, excluded and unknown. Include separate totals for words, unique variants and coverage gaps; volume is not a measure of writing quality.

## 5. Implementation and verification
Build the standalone analyzer and report first with synthetic text fixtures, not final flavor text. Extend the same tool when the real dialogue/state systems are introduced; no second schema or parallel evaluator.

Acceptance tests:
- A generic greeting is eligible in multiple cells but counted once in corpus totals, and never as bespoke coverage.
- A hostile/devoted combination with no eligible entry is flagged; adding a broad fallback changes it to fallback-only, not complete.
- A specific high-priority entry shadows a general one according to the actual selection policy; impossible conditions and invalid IDs are reported.
- Numeric boundary, AND/OR/NOT, missing field, unknown vs excluded, repeated text, choices and broken references are covered.
- Adding a new personality/state/context or dialogue entry changes the generated report without editing report code; deterministic output for identical input.
- Headless run reports structural errors with a nonzero exit code; sparse coverage is advisory unless explicitly configured as a gate. Report generation works without art or running Godot scenes.

Later integration: in-game state override, live eligibility trace and seeded dialogue/playtest logs (entry ID, state, candidate pool, chosen branch, repetition). Keep observed play coverage separate from theoretical coverage. Manual playtesting remains necessary for naturalness, variety and emotional impact.

See [technical references](TECHNICAL.md) for the command, schema, evaluator and tests, and [feature status](FEATURES.md#interaction-and-persistent-state) for TEXT-06.
