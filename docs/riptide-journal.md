
### BC7 dictionary: every streamed BC7 texel was decoded one pixel off (fixed 2026-11-30)
Symptom -> cause -> fix -> detection, as the journal asks:
- **Symptom**: nothing named yet. Streamed BC7 textures are the bulk of the title's art, and
  a one-pixel index shift predicts block-level wrongness across heat/refraction/animation.
- **Cause**: the dictionary entry's 32 index words are [widths, residual 0 .. residual 30].
  Microsoft's decoder (BCPack.dll) takes word 0 as pixel 0's index, so every stored index
  lands one pixel later and the last spills into set 1 (0 bits, unused). Our parse skipped
  the widths word and read 31 slots, placing residual 0 at pixel 0: the whole prediction is
  shifted by one pixel. Upstream's comment ("the widths again in all entries but the first")
  described the bytes; it was the decoder's reading of them that we had wrong.
- **Evidence**: our cpack-tables.bin is byte-identical to mandy's (77,982 bytes, SHA-256
  1F1D4760...), so this is interpretation only. trustno1 9de61c5 carries a test checked
  against BCPack.dll; mandy measured **2,101,646 of 2,866,176 blocks of 381 of the title's
  BC7 streams wrong** the old way and none the new way (BC1-BC6 alike either way). Our own
  probe after the change: 255/255 entries give widths in slot 0, bits[1] == 0 throughout,
  and the last residual in set 1 - exactly the verified layout.
- **Fix**: read all 32 slots in order (parity/bc7-slots, 2492daa); the BC7 table test is
  now trustno1's, which asserts layout rather than our own anchor inference.
- **Detection**: cargo test -p victory-formats (43 pass); a texture that streamed wrong
  would still pass, so the in-game check is a streamed BC7 surface looked at closely.

### projectleonida/mandy audited (2026-11-30) - cherry-pick, do not adopt
A sibling port (not our lineage) from VIctory/VIctory-NVIDIA/aki forks; 3,678 stars, created
2026-11-23, head e76908. Self-reported: 16-18 fps at ~10.5k draws on an RTX 4060 Ti 16 GB,
submit thread ~56 ms - **worse CPU than our 43-50 ms**. Its own launcher says the glass door's
squares are "not looked at yet", so there is no proven aquarium fix anywhere.
Worth porting, ranked:
1. **Paired-lane wave64 lowering** with a 44-hash PAIRED_FOR list naming
   CS_IrradianceCache_Shade, _ShadeSecondary, _IntegrateIrradianceSH, CS_DeferredFallback_*,
   cluster lights and four temporal resolves. Measured 70.5-71.7 -> 67.9-68.3 ms with five
   programs paired; its own note says water "still draws blocks". This is the one mechanism
   aimed squarely at unwritten irradiance cells, which is our smear.
2. **BC7 32-slot decode** - done, see above.
3. **Motion-blur downsample skip** (four CS_MotionBlurDownSample*), says smears/stale blocks
   went in 670 frames. Direct A/B for blockiness on camera turns.
4. **SECTION_MB=16** - 16 MiB page-file sections: walking/turning 105.1 -> 91.7 ms, mapping
   thread 46.2 -> 20.7 ms (ours is one section per allocation).
5. INDEX_HEAP_SPANS (-1.6/-4.8 ms), COPY_SCOPED (-0.8/-2.2 ms), TEXTURE_HASH_BACKOFF,
   SMALL_BUFFER_POOL, THIN_THREADS=6.
6. LEONIDA_LDS_BOUNDS_EXEMPT for 25 face programs - our bounds are on with no exemption, so
   their "faces with only eyes and teeth" bug is latent here.
Not applicable: its ambient rework, trainer/Lua, asset tooling, the Vulkan runtime.
