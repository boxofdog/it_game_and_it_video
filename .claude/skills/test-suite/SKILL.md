---
name: test-suite
description: Run the project's automated tests: the full suite before shipping, or a
  quick suite for the area just changed. Use when the owner says suite
  or quick suite, and before every push.
---

## Procedure

1. Re-import after adding scripts or models (`godot --headless --import --path .`).
2. Quick suite: `tools/run_tests.sh <names>` for the tests covering the change (see the checks column of the [technical index](../../../docs/TECHNICAL.md)).
3. Full suite: `tools/run_tests.sh` with no names (about a minute: fixed-fps runs as fast as the machine allows).
4. For each failure, read the log and decide: caused by this change, flaky (rerun once), or someone else's (see the bisect-failure skill).
5. Report pass counts and every failure honestly, with the numbers.

## Project conventions

- Every suite runs headless with `--fixed-fps 60` ([README](../../../README.md#headless-tests)).
- New behaviour gets a check in the matching suite; new state gets a save test.

## Tools

- [tools/run_tests.sh](../../../tools/run_tests.sh): logs in `reports/tests/`
- [tests](../../../tests)
