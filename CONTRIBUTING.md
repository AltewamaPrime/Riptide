# Contributing to Riptide

Riptide is a fork of [foxhound](https://github.com/readmet3xt-lab/foxhound), itself
built on [VIctory](https://github.com/Marvisak/VIctory). GPL-3.0-or-later, and the
credits of the whole lineage stay in `README.md`. Contributions are welcome, but
this project has one unusual rule that keeps it honest:

> **A change is accepted on a measurement, not on a description.**

That applies to us as much as to you. If you send a fix, send the number it moved,
the scene it moved in, and the log line that proves the mechanism fired.

## You need

- **The game**, owned and installed by you (Xbox build 1.0.2.1). Nothing of it is
  in this repository and nothing of it may be committed. No executables, no assets,
  no caches, no logs with the game's data in them.
- **Windows 10/11 and an NVIDIA card.** Our reference machine is an RTX 5070 12 GB.
  At 12 GB, 1440p internal plus ray tracing sits at ~11 GB — a smaller card is not a
  fair comparison for these numbers.
- **Rust 1.98.1** (`rust-toolchain.toml` pins it), and the VS 2022 build tools.

## Build, warm, run

```
cargo build --release                       # ~30 s clean
target\release\victory.exe shaders <game folder>   # ~15 min, ~1 GB of translations
target\release\victory.exe warm                    # compile the pipelines a run uses
```

Warming is not optional: without it the first session compiles shaders while you
play, and every frame line is noise. A missing pipeline book makes `warm` exit
non-zero — that is normal on a fresh cache; run the game once, then warm again.

## The parity configuration

Our numbers are measured with the title's own ray tracing on, nothing skipped:

```
VICTORY_BVH_BUILDER=1
VICTORY_NATIVE_1440P=1
VICTORY_AMBIENT=0
VICTORY_AMBIENT_SPECULAR=0
VICTORY_AMBIENT_AIR=0
VICTORY_LEAVE_OUT=
VICTORY_WC_NO_BACK=0
VICTORY_FRAMEGEN=0
VICTORY_MEMORY_FAULTS=8192,49152
VICTORY_MEMORY_READY_MB=16
VICTORY_WAVE_FOLDED=1
VICTORY_TEXTURE_NO_WAIT=1
```

Do not change three of these at once. One switch, one build, one session.

## Measuring

Read `docs/measurements.md` before your first comparison. In short:

- same save, same route, **same time of day** in game, 60 seconds **moving**;
- quote the **median** of the frame lines, and say whether the run was moving or
  standing — standing is 30–50 % faster and comparing across the two is how a
  false win is born;
- exclude frames where `dropped … (N being made)` is non-zero;
- paste the frame line, the preparing split, and the card-clock line for the
  median frame, not a description of the picture.

## What helps most

1. **Reproducible measurements** — before/after on the same route, with the lines.
2. **Bug reports with log lines.** "It stutters" cannot be fixed; a line that says
   `dropped 210 … (0 being made)` can.
3. **Ports with an A/B.** If a sibling fork fixed something, port it and show the
   delta. This is the highest-value contribution there is.
4. **Instrumentation before fixes.** A counter that proves a mechanism fires is
   worth more than a fix that happens to correlate with an improvement.

Open work lives in the repository's issues; each one states how it will be
accepted. Claim one before starting so two people do not write the same patch.

## What will not be merged

- Anything requiring the game's files, or redistributing them.
- Binaries, launchers that fetch theirs, or code of untraceable provenance.
- Performance claims without a measurement.
- A picture made worse to make the number bigger, without saying so.
- A patch that cannot be reverted with one switch.

## Credits

`README.md` lists the lineage. Add your name for your change; removing someone
else's is a reason to close the PR.
