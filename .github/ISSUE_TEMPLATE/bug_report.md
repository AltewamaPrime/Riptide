---
name: Bug report
about: A crash, a visual fault, or a frame-time regression
labels: bug
---

## Build

- Commit or tag:
- Launcher (`play-gta-*.ps1`) and any `-More` switches:
- GPU and driver:
- Output / internal resolution, DLSS and frame generation:

## What you see

<!-- The symptom, and whether it is constant or occasional. -->

## Where

- Scene and mission:
- `N draws/frame` from the frame line:

## Frame line

```
<paste the frame line here>
```

## Log lines

Paste any that appear, exactly:

- [ ] `Exceeded VRAM budget`
- [ ] `does not translate`
- [ ] `dropped N without a host pipeline`
- [ ] `no free dynamic descriptor slots`
- [ ] `unhandled exception`
- [ ] other

```
<paste>
```

## Crash (if any)

- Minidump path (`%LOCALAPPDATA%\victory\<build>\data\*\temp\`):
- Last 40 lines of the log:
- Did `nvgpucomp64.dll` appear in a first-chance exception line?
