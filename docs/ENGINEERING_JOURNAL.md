# Engineering journal

This records evidence in the repository, not a complete history of every investigation.

- The constrained search was checked against exhaustive search on generated small graphs. `core/src/solve.rs` configures 4,000 property cases in `equals_full_search`; `gap_is_honest` checks the reported gap when labels are limited. The state file says the core is complete, while performance on real production regions remains open.
- A counterexample showed that the direct-only route searched a narrower area than route selection and could return a different route. The regression is retained in `core/tests/routing.proptest-regressions`; `docs/STATE.md` says direct-route timings still need to be measured after the fix.
- Damaged binary data received explicit rejection and no-panic coverage: `core/src/format.rs` has `rejects_damage`, and `core/src/search.rs` has `damaged_files_never_panic`.
- The app integration had a map crash caused by an infinite loop in `MapState.run`. The merge commit `e179035` records the fix; `docs/STATE-APP.md` says the merged `Root.kt` was translated but not yet operated end to end.
- The project moved from the earlier server-assisted plan to local-only operation. Commit `908c773` records the rename to Longcut and server removal; `docs/STATE.md` says the server is gone and the app still needs end-to-end offline checks.
- Model work is not fully validated. Commit `c8c6b9e` records training/export, while `docs/STATE.md` says tiles 3–9 remain and `features::tests::matches_python` needs generated model and points files. Those missing inputs are not a passing test.
