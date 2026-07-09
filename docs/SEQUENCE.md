# SEQUENCE - build order

Route: Vertical-Slice-Growth + Organic-Expansion
Living whole: the Phoenix LiveView home page renders only the confirmed outside-inside dashboard and the Syncept corpus stays checkable.
Aliveness check: elixir scripts/spec_check.exs --docs docs
  (Phases 5+: add --impl lib/office_security_center/concepts && mix compile --warnings-as-errors && mix test)

## Concept map (Phase 1 output)
| Concept | Purpose (one line) | Score | In first slice |
|---|---|---:|---|
| Requesting | Reify browser requests such as viewing the fixed dashboard. | 3 | yes |
| SnapshotPresenting | Present a time-bounded dashboard snapshot with severity and grouping. | 4 | yes |
| SignalCorrelating | Identify when outside exposure and inside activity are the same account or person. | 3 | yes |
| PromptRecommending | Convert urgent or check signals into CEO-delegable prompts. | 2 | later |

## Expected syncs (names only at Phase 2)
- view_wall_snapshot: Requesting.view_wall -> SnapshotPresenting.show
- surface_cross_wall_signal: SnapshotPresenting.show -> SignalCorrelating.correlate
- suggest_next_prompt: SignalCorrelating.correlate -> PromptRecommending.recommend

## Order
First slice (one observable end-to-end behavior): visiting `/` shows the fixed outside-inside dashboard.
1. [x] Phoenix + LiveView scaffold
2. [x] Static first slice from the source HTML fixed to the outside-inside dashboard
3. [ ] Requesting concept spec -> checked
4. [ ] SnapshotPresenting concept spec -> checked
5. [ ] view_wall_snapshot sync -> checked
Expansion:
6. [ ] SignalCorrelating concept spec -> checked
7. [ ] PromptRecommending concept spec -> checked
8. [ ] sync engine wiring -> integration test green

## You are here
-> Phase 2 complete; next transition is Phase 3, writing the Requesting and SnapshotPresenting specs before moving dashboard state out of the LiveView template.
