# What the BVH work unlocks beyond ray tracing

The ray-tracing programme ([riptide-rt-programme.md](riptide-rt-programme.md)) needs the title's
acceleration structures unpacked and walked. That work is not only an RT enabler: reading a format we
currently cannot read opens at least three other questions, and this page is so they are not
forgotten if M0 succeeds — or if it fails and we sell the work short.

Every number here is from our own logs or is marked as not yet measured.

## The measurement that makes this worth doing

From twelve sessions in one night, the same line every time:

```
title memory by address: ... per frame 19 dispatches that read, 215-366 that build,
  90-1100 pages that had no copy, ...; N pages looked at, KB changed
```

**Between 215 and 366 builder dispatches a frame** — about 300 typical — against 19 that read. The
builder is not a per-load cost; it is part of every frame we render, and it runs whether or not
anything in the structure changed.

We currently know almost nothing about them: what each one builds, what inputs it reads, or whether
its output differs from the previous frame's. That is the gap the unpacking closes.

## Spillover 1 — rebuilds that rebuild nothing

> **Checked against the code, 2026-12-02: the count is worth a day, the skip is a trap at this layer.**
> "dispatches that build" counts calls to `memory::ready` (`memory.rs:965`), not GPU dispatches; it
> includes *any* raw-address writer (`draw.rs:2109-2119`), and it counts attempts whose bind later
> fails, so ~300 is an upper bound.
>
> What a cheap "same as last frame" counter can see is `(shader, root constants, written UAV ranges,
> dispatch size)`. What actually decides a rebuild's output is invisible to that tuple: instance
> descriptions written by the CPU into upload memory at the same address every frame (`list.rs:1714`),
> raw pointers taken from memory at run time (`memory.rs:26`), buffer atomics and counters
> (`draw.rs:2395`), inter-stage ordering through memory, and the refit that uses the previous output
> as input (`docs/fork-ray-tracing.md:25`). There is also no 1:1 map from dispatch to structure: one
> dispatch writes several UAVs, and several stages can write one structure (`pipeline.rs:241`).
>
> So: **instrument the count** (it says how much of the ~300 is literal repetition), and if it is high,
> the follow-up is per-structure dependency tracking **from the unpacked format (M0)** — not a skip
> here. Skipping at this layer would show as stale shadows or a frozen sun, i.e. a picture defect, and
> we would not be able to attribute it.

**Question:** of those ~300 dispatches, how many produce the same structure as last frame?

**Why it could pay:** the GPU is 84 % busy in our frame, and ~300 compute dispatches are part of what
fills it. If a meaningful share rebuilds a structure whose inputs did not change, skipping them is
GPU time — and it needs no hardware RT, no BLAS, no preview API. It is a switch and a counter.

**How it would be measured:** with the format readable, hash each structure's input pages per frame
and count `builds whose inputs were unchanged`. If that count is large, try skipping and measure
`on the GPU` ms in the frame line, at the same draw band. If it is near zero, the builder is honest
and we stop asking.

**First step, before any skip:** an instrumented count only. A skipped rebuild that should have run
shows as stale shadows or a frozen sun — a picture defect, not a crash, so the counter comes first.

## Spillover 2 — what the structures actually cost

**Question:** how many bytes of packed structure do we hold, and which of them does anything read?

**What we know:** an earlier branch measured **172 MB of packed structures in 1,697 structures**, and
**1,113 MB held for no packed structure** (`ws/as-memory`, not in daily). On a 12 GB card, that second
number is a whole texture class.

**Why the format matters:** without it, "held for no packed structure" is a name for a box we cannot
open. With it, we can say which arena bytes are structure, which are padding, and whether a structure
still referenced by the pool is still read at all.

**Risk of being wrong here:** the pool exists because freeing what looks unused caused black loads
before. Any change must keep that history in mind — measure, do not assume.

## Spillover 3 — a corpus of real data for the emulated path

**Question:** does our emulated node test agree with the title's own nodes, not just with our test
scene?

**What exists:** `crates/victory-shader/src/bvh.rs` is the reference, and the GPU harness compares
emitted DXIL against it over a generated case list. Those cases are synthetic — our own scenes,
our own rays.

**Why it matters:** the emulated path shades every lamp and sun shadow the game draws. If a dumped
structure can be fed to that harness, the comparison becomes "our emulation versus the game's actual
data" — the same class of proof as the bit-exact tests, against reality instead of our assumptions.

**How:** the walker from M0 already produces node lists; feeding them into the existing harness is a
test-plumbing job, not a new mechanism.

## What a contributor would build

One tool, three uses:

```
victory bvh <dump-folder> <address>            # print one structure: header, node counts, packed?
victory bvh <dump-folder> --list               # every structure found, size, packed, first/last frame
victory bvh <dump-folder> --triangles <address># emit triangles (feeds the BLAS and the test corpus)
```

The walker is written once. RT uses its triangles, spillover 3 uses its node lists, spillover 1 uses
the per-frame comparison, spillover 2 uses the byte accounting.

## Order and cost

| step | blocks | effort | needs the game |
|---|---|---|---|
| dump → address map → structure scan | everything | days | no (dump exists) |
| unpack one structure | M0, all three spillovers | days-weeks, **the gate** | no |
| walker + `victory bvh --list` | spillovers 1-3 | days | no |
| triangles + reference validation | M0 verdict, RT M1 | days | no |
| builder dispatch accounting | spillover 1 | a day of instrumentation + one session | one session |
| bytes accounting | spillover 2 | days | one session |

Nothing in the first four rows needs the game running, which is why they can be done by anyone with
the dump and the tree.

## The honest caveat

Understanding a format is not a feature. Each of the three spillovers has a number attached, and each
ends with either a measured change or "no gain, stop". If M0 fails — the structures cannot be unpacked
— this page still has value: it tells the next person which doors the format closes.
