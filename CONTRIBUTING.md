# Contributing to Riptide

Riptide is a fork of [foxhound](https://github.com/readmet3xt-lab/foxhound), itself
built on [VIctory](https://github.com/Marvisak/VIctory). Contributions are welcome,
but this project has one unusual rule that keeps it honest:

> **A change is accepted on a measurement, not on a description.**

That applies to us as much as to you. If you send a fix, send the number it moved
and the scene it moved in.

## What helps most

1. **Reproducible measurements.** Same save, same route, same draw count, before
   and after. The frame line is the unit of proof.
2. **Bug reports with log lines.** A report that says "it stutters" cannot be
   fixed; one that says `dropped 210 ... (0 being made)` can.
3. **Ports from the ecosystem with an A/B.** If a sibling fork fixed something,
   porting it with numbers is the highest-value contribution there is.
4. **Launcher and documentation fixes**, especially when they stop someone from
   running the wrong build.

## Ground rules

- **Licence:** GPL-3.0. By contributing you agree your work is under it, and the
  credits in `README.md` are kept.
- **No game files.** None are included, linked, or described. Do not attach them,
  mirror them, or point at a download. Issues asking for them are closed.
- **No binaries from strangers.** Untraceable builds, "prebuilt" zips and
  password-protected archives are not accepted, and are usually malware.
- **No untraceable code.** If a patch's provenance cannot be followed to a public
  repository (for example code only known from a deleted repo), say so and expect
  it to be reviewed line by line or declined.
- **One change per pull request.** Two unrelated fixes in one branch cannot be
  measured separately, so neither gets merged.
- **Say what it costs.** An fps gain that costs VRAM, image quality, or a new
  crash path is not a gain until the trade is written down.

## Build and run

Requirements: Rust (toolchain pinned), VS Build Tools with the C++ workload, and
your own copy of the title. NVIDIA Streamline is needed only for DLSS and frame
generation.

```powershell
cargo build --release -p victory
```

Then use the launchers in the desktop folder (`play-gta-pre5.ps1` is the current
base). They set the measured switch set, keep a per-build cache, and run the
prepare step:

- `victory shaders` translates the title's shaders (2–4 minutes once per shader
  tree);
- `victory warm` compiles the pipelines earlier runs used (about 16 minutes for
  ~88,000 on a 5070).

A cache directory needs three files from an older cache before `warm` does
anything: `known-pipelines.bin`, `known-shaders.bin`, `early-pipelines.txt`.
Without `known-shaders.bin`, `warm` prints `N to make` and then `0 made` and
exits 0 — a silent no-op. If you hit that, copy the three files and re-run.

Logs: `%LOCALAPPDATA%\victory\logs`. Caches: `%LOCALAPPDATA%\victory\<build>`.

## Reporting a bug

Open an issue with:

- the commit or tag, and which launcher you used;
- GPU, driver version, output and internal resolution, DLSS and frame generation
  on/off;
- the scene and the `N draws/frame` figure from the frame line;
- the **frame line** itself, e.g.
  `27.1 fps, 36.9 ms/frame (26.5 preparing: copies 11.7 ms 49.6 MB; 0.0 on the GPU; 6.7 copying back)`;
- any of these log lines, exactly: `Exceeded VRAM budget`, `does not translate`,
  `unhandled exception`, `no free dynamic descriptor slots`, `dropped N without a host pipeline`;
- for a crash, the minidump path under
  `%LOCALAPPDATA%\victory\<build>\data\*\temp\` and the last 40 lines of the log.

## Pull requests

1. Branch from `main`; keep it to one logical change.
2. Put the evidence in the description: the same scene before and after, with
   draws, fps, and the frame line.
3. State the cost: fps, VRAM, picture, or stability, and the switch that turns the
   change off.
4. If the change touches shader translation, say so — it invalidates every cache
   and needs a full warm.
5. Never claim a gain you have not seen on your own machine.

The PR template asks for exactly this. If a section does not apply, write "n/a"
rather than deleting it.

## What will not be merged

- Anything requiring the game's files, or redistributing them.
- Code of untraceable provenance.
- Performance claims without a measurement.
- Changes that make the picture worse to make the number bigger without saying so.

## Credits

`README.md` lists the lineage. Add your name for your change; removing someone
else's is a reason to close the PR.
