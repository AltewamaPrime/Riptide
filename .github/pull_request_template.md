## What this fixes

<!-- One paragraph. The symptom, not the implementation. -->

## Evidence

Same scene, same save, before and after.

- Scene and `N draws/frame`:
- Hardware and settings (GPU, resolution, DLSS/FG):
- Before:
  ```
  <frame line>
  ```
- After:
  ```
  <frame line>
  ```
- Log lines that prove the change (e.g. `dropped N`, `does not translate`,
  `Exceeded VRAM budget`):

## Cost

<!-- fps, VRAM, image quality, stability. Say the trade out loud. -->

## Switch to turn it off

<!-- Env var, default on/off, or "none". -->

## Does this change shader translation?

<!-- Yes = every cache is invalid and a full warm is needed. Say so. -->

## Checklist

- [ ] Built in release and run on my own copy of the title
- [ ] A/B measured on the same scene, not two different ones
- [ ] No game files, links to them, or binaries of them
- [ ] GPL-3.0, credits kept
- [ ] One logical change in this PR
