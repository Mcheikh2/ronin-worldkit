## What this changes and why

<!-- One topic per pull request. Link the issue if there is one. -->

## Checklist

- [ ] `godot --headless --path . -s res://tests/run_tests.gd` passes locally, and `tests/last-run.txt` is updated
- [ ] New behaviour has a test; a bug fix has a test that failed before the fix
- [ ] Generated worlds are unchanged, **or** the golden hashes were regenerated with `tests/update_golden.gd`
      and `CHANGELOG.md` says "changes worlds"
- [ ] No global RNG, clock or thread-order dependence added (see CONTRIBUTING.md, "Determinism rules")
- [ ] Public API changes are in `docs/API.md`; user-visible changes are in `CHANGELOG.md`
- [ ] Stage changes: benchmark tables before and after, with the machine they were measured on
- [ ] Third-party code, fonts or assets are listed in `THIRD_PARTY_NOTICES.md` with their licence

## Benchmark (if a stage changed)

<!-- Paste the "Minimum of 3 runs" table from tests/benchmark.gd before and after. -->
