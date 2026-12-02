# Status

Done / in progress / blocked. Every line carries a commit, a log path or an issue. If a line has none,
it is a claim, not a status.

**As of 2026-12-02.**

## Done, with evidence

| item | evidence |
|---|---|
| M0 gate: dump â†’ structures â†’ triangles | `docs/rt-m0-gate.md`; reproduced by hand: 360 triangles, 5,000 rays, 0 mismatches |
| descriptor cache works (100 % hits, 0.18 Âµs) | journal 12-02; 2 % of frame, **not credited** |
| indirect merge: 0 of ~11,600 executions join | journal 12-02 |
| constants-once: 81 % fills collapse, no frame change | journal 12-02; rejected |
| placed-map shards: contention 7.2 % â†’ 0.7 % | journal 12-02; not credited |
| refresh sift (skip 5,200 of 6,700 flushes) | journal 12-01; **adopted** |
| staging-ring race: 0 across 499 frame lines | #7 closed |
| depth twin barrier: no difference either way | journal 12-02; profile archived |
| picture proof tool | #22 / PR #28 |
| four of five shadow-mask trace programs translate | #30 merged; not yet ported into our build |
| A/B harness with warm-up and draw-band refusal | `tools/measure.ps1`, `docs/measurements.md` |

## In progress

| item | where |
|---|---|
| M1: one static BLAS at load (build ms, AS bytes, scratch) | subagent on `ws/rt-blAS` |
| Native-port project (separate repo) | session `ses_dcb90d0ceffeRTo1efBehB2S9z`, `repos\riptide-native` |

## Blocked / parked, with the reason

| item | why |
|---|---|
| #4 tearing | three negatives; needs a clip that names the profile |
| #9 real budget + LRU | hard; no design that survives the black-load history yet |
| CLAS/PTLAS | preview + Windows Developer Mode; revisited when retail |
| typed upload (#23) | design merged, prototype not started |

## Open issues

#25 replay with the builder Â· #27 M1+M2 Â· #24 five trace programs Â· #23 typed upload Â· #29 builder
dispatch count Â· #21 A/B that refuses Â· #9 budget Â· #4 parked Â· #1 lamps
