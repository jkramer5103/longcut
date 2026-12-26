# Risks

| What must hold | How it can fail | Existing coverage | Still unverified |
|---|---|---|---|
| Routing uses only permitted edges and never exceeds its time budget. | Access bits or profile costs admit a forbidden way, or a route exceeds its cap. | `core/src/solve.rs`, `equals_full_search` checks feasible results against exhaustive search; `core/src/cost.rs` has unit tests for profile access. | Full regional graphs, all legal edge cases, and measured end-to-end route time on a phone. |
| Routing stays within the configured search limit and reports approximation honestly. | Label truncation hides a better route or understates the remaining gap. | `core/src/solve.rs`, `gap_is_honest`. At most 60,000 labels are kept. | Large real-region optimality and the actual gap distribution. |
| A loaded region works offline and its package is intact before use. | Missing or damaged graph/search data is accepted, or a map asset is absent. | `core/src/format.rs`, `rejects_damage`; `core/src/search.rs`, `damaged_files_never_panic`. `RegionLoader` checks SHA-256 and activates atomically. | End-to-end airplane-mode routing/search with shipped region packages; package damage and interruption on device. |
| Location stays on device unless the user explicitly shares a route. | A component sends fixes or route coordinates outside the device. | `docs/ARCHITECTURE.md` describes the local core/JNI contract. | Network inspection of the complete app, including dependencies and share flows. |
| Guidance tolerates noisy or missing GPS without unsafe directions. | Jumps cause false off-route alerts or stale fixes produce misleading steps. | `core/tests/nav_traces.rs` with made-up ways, `core/examples/soak.rs` with random trips on real regions and poor GPS. | Real-device tracks, weak GPS, background limits, and spoken/vibration guidance. |

The budget is 2 seconds for a 10 km route on a phone.
