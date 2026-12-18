# Dialogue coverage

<!-- mirror:coverage-command -->
<a id="shared-coverage-command"></a>

> ```
> godot --headless --path . -s res://tools/dialogue_coverage.gd
> ```
> Open `reports/dialogue_coverage/index.html`. Rerun after changes.

<!-- links -->
[Source · data/dialogue/README.md](../data/dialogue/README.md#shared-coverage-command) · [docs/DIALOGUE_COVERAGE.md](DIALOGUE_COVERAGE.md#shared-coverage-command)
<!-- /shared -->

The report measures possible selections. Playtesting establishes what people actually hear and whether the dialogue feels right.

## Read the report

- Filter the local HTML heatmap or table by context and speaker. Inspect a cell for entry IDs, text, source, conditions, priority, fallback and choice paths. JSON and CSV support comparison.
- Separate **eligible** lines matching a state from **selectable** lines that survive priority. A high-priority greeting can hide an eligible one.
- **Specific** means explicitly conditioned on the dimension being measured. A personality-specific line can still be generic for hostility. Check each axis and the combination.
- Distinguish empty, fallback-only, below target and met target. Without a target, interpret counts directly. A documented exclusion differs from an unknown combination, which cannot pass.
- Numeric conditions can cover only part of a bucket. Inspect boundaries and partial flags. Treat capped or sampled results as incomplete.
- Count unique entries independently of weights, repeated IDs and bubbles in a sequence. Track choices, duplicate text, authored variants and word totals separately. One shared line across many cells adds one entry to the corpus.
- Compare static availability with repeat scenarios for cooldowns and once-only lines. Flag choices without eligible continuations.

## Maintain the analyzer

Use the same registry, conditions and selector as the game. Enumerate only relevant dimensions. Adding a state, speaker or entry through data should update the report without code changes.

[Coverage tests](../tests/test_dialogue_coverage.gd) exercise synthetic fixtures without scenes. Preserve deterministic results for identical inputs and seeds. Check missing values, broken references, boolean logic, numeric boundaries, shadowing and duplicate text.

For example, a hostile greeting with no line is a gap. Adding a shared fallback makes it speakable. Only an explicitly targeted line adds hostile-specific coverage.

Keep generated reports out of Git. See [tool source](../tools/dialogue_coverage.gd) for options and exit codes. Keep future observed play logs separate from theoretical coverage.
