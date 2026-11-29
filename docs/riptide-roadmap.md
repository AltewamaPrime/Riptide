# Riptide — what we can improve, ranked by measured size

Every number here is from a real session on this machine, not an estimate. Where
an item is an estimate it says so. Update it as items are proven or killed.

## The frame, measured

The card is not the limit at high draws. Each frame line joined to that second's
card-clock line (264 samples, compile frames excluded):

| draws | frame | card busy | card idle while WE prepare |
|---|---|---|---|
| 2–4k | 34.2 ms | 54 % | 13.2 ms |
| 4–6k | 36.3 ms | 67 % | 10.2 ms |
| 6–8k | 75.5 ms | 47 % | 11.7 ms |
| 8–10k | 87.7 ms | 46 % | 19.8 ms |
| 10–12k | 133.8 ms | 37 % | 23.0 ms |

So the frame is CPU-bound and the GPU sits idle waiting for us. The ceiling, if
the CPU side were free, is the card's own work: **~40 ms at 8k+ draws = 20–25 fps
against 12–14 today.**

### Where the submitting thread's time goes (median per frame)

The line `preparing per frame, the submitting thread: …` (host.rs, 1 Hz) splits
it. Shares at 9k+ draws, total ~61 ms of submission work:

| item | ms | share |
|---|---|---|
| the lists' steps: refreshes (data moved) | 18.0 | 29 % |
| the lists' steps: the range/flush machinery around them | ~20 | 33 % |
| copies in the card's memory (CPU side → card) | 6.9 | 11 % |
| planning steps done on the card | 5.8 | 9 % |
| copies and fills (title's own CPU copies) | 3.4 | 6 % |
| asking the write watch | 3.8 | 6 % |
| waiting for flights | 3.2 | 5 % |

**84–86 % of the refresh ranges copy nothing**, at every draw count: 8,112 of
9,186 ranges at 4.4k draws, 7,316 of 8,700 at 6–9k. That is the single largest
fact in this document. The cost is not the bytes; it is deciding, ~9,000 times a
frame, that there are no bytes.

## Ranked opportunities

Each entry: what, evidence, expected gain, risk, how to prove it.

### 1. The refresh list: fewer, coarser steps — 10–25 ms at 9k+ (est.)
- **What:** ~20,000 refresh steps a frame (about 4,500 copies), 84 % of them
  no-ops. The per-step cost is the walk, the dedup, the flush grouping and the
  thread hand-off — not the page check.
- **Evidence:** the 1 Hz split above; `refreshes 9.0 in 38 flushes of 9186, 8112
  of them known to copy nothing, 8496 on several threads`.
- **Gain:** if the no-op fraction were decided per copy instead of per step, the
  29 % + 33 % buckets shrink together.
- **Risk:** medium. This is the hottest path in the layer and has burned the
  project before (over-broad intervals removed the device; per-dword sends blew
  up geometry). Coalescing ranges that are *already known unchanged* is the safe
  half.
- **Prove:** byte-equality replay of one heavy frame (same bytes copied, same
  order irrelevant) plus `refreshes … in N flushes` at matched draws.

### 2. In place: the card reads the title's own heap — 8–12 ms (est.)
- **What:** `VICTORY_PORT_CONSTANTS=1` places the title's 174 MB graphics-heap
  span in a D3D12 heap opened on its own pages. Then `gpu_writes`, `writing`,
  `copy_back` and `update` all return immediately: no refresh, no snapshot, no
  compare, no fill.
- **Evidence:** port.rs:1–51 (the whole design), shadow.rs:3424/3474/3592/4118,
  and the doc's own accounting: today that span costs **17 MB a frame in ~600
  pieces** plus **~6,000 constant-buffer fills a frame** that wait for flights.
- **Gain:** removes 17 MB of the refresh volume, the fills' waits, the card
  copies for that span, and the compares.
- **Risk:** medium, visible. The stated assumption is that our CPU-side reads of
  that memory see what the title's CPU wrote, not what a submission still in the
  air wrote — in place nothing waits for flights. Symptom: a constant or a skinned
  pose reading one frame stale after a fast turn.
- **Prove:** one same-route run: `copies … ms … MB` must fall by ~17 MB, the
  `refreshes` figure must fall, fps at matched draws must rise, and nothing may
  look stale. Zero code: profile `inplace`.

### 3. Copies into the card's memory: the send path — ~3 ms
- **What:** the send buffer is a `D3D12_HEAP_TYPE_UPLOAD` mapping
  (write-combined) — `send.rs:138-160` → host.rs:9250-9287. The code's own note
  says a write-back buffer moves the same bytes ~2× faster.
- **Evidence:** send.rs:126-136 (3 ms for 73–93 MB via upload vs 8–9 ms via BAR
  says the opposite direction is worse, but the write-back middle ground is
  untried); the pair list does 8-byte stores into WC memory, the worst pattern.
- **Gain:** ~3 ms on this bucket, plus the pairs become cached stores.
- **Risk:** low. It is the same bytes into a different memory type; the card
  reads it over PCIe while idle.
- **Prove:** the send line's ms for the same MB.

### 4. Planning steps done on the card — 5.8 ms
- Not yet investigated. It is 9 % of submission work and grows with draws.
  Needs the same treatment: read the code that fills it, then decide.

### 5. Texture upload duplicates — 1–5 ms
- Several descriptor slots can share one host texture and each re-stages and
  re-uploads it in the same pass (`draw.rs:3656`). Invisible to every counter.
- The 43.7 GB itself is fine (~56 MB/s, ~56 MB of a 96 MiB/frame budget).
- **Prove:** per-resource upload counter, or `VICTORY_CARD_ACCOUNTING=1` first.

### 6. Copies and fills (the title's own CPU copies) — 3.4 ms
- Cannot be removed; a title copy whose destination would be in place is refused
  and falls back to CPU (host/place.rs:205), so item 2 can *add* work here.
  Watch this bucket when testing in-place.

## Rejected — do not research again

- **Lazy upload ("upload only what is read").** Already the design:
  `Step::Refresh` per bound view, per-page `if taken == 0 || write > taken`
  (shadow.rs:4305). The only unimplemented piece is the CPU→card send shipping
  all of `Card::dirty`, worth single-digit MB.
- **GPU-only copyback (maren's `VICTORY_GPU_ONLY_COPYBACK`).** Needs a CPU-read
  hook this model does not have; ceiling is the copy-back, 4–5 ms of a 70 ms
  frame (6–9 %). A redesign for one fps.
- **Writing 3.9 GB/s as a memcpy problem.** The "copies 24.6 ms / 96.6 MB"
  quotient mixes a serial step loop with a parallel refresh span and excludes
  the refresh bytes from its own numerator. Do not tune memcpy off that number.
- **Texture volume (43.7 GB/13 min).** Legitimate streaming at ~56 MB/s.
- **Over-broad intervals (sizeless root views, whole-heap bindless sweeps).**
  Where an order of magnitude lives, and exactly what removed the device before.
  Revisit only after items 1–2, with a replay harness.

## How we work now

- One launcher, one Steam option: `play-riptide.ps1`, profile chosen by
  `%LOCALAPPDATA%\victory\riptide\profile.txt` (desktop `Riptide profile.cmd`).
- The user plays; the machine runs one experiment at a time, one variable.
- Nothing is pushed to the fork before the user tests it.
- A result is only accepted with: matched draws, compile frames (`being made > 0`)
  excluded, interleaved where possible, and a visible-symptom check.
