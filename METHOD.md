# How FPV Latency measures, and what real recordings taught us

The method starts from Joshua Bardwell's [fpv-latency-tool](https://github.com/joshuabardwell/fpv-latency-tool): film a
hard flash and the goggles together at a high frame rate, find each transition in both, time the goggles from the
source. This page records where FPV Latency goes further, and why: each change came from a real recording.

## The reference recording (Dec 12 2026)
Air75 II (analog, BetaFPV C03 camera, auto exposure that can't be turned off) filming the web flasher's patch on a
computer screen; iPhone 18,1 at 240 fps, 1080p, 5437 frames, 46 flashes. Export kept outside the repo
(`~/Downloads/Latency 2026-12-12 14-57-30` video, `data.json`, `flashes.csv`). Re-analyse an export with
`swift run latency-cli "<export> data.json"`.

| | Bardwell's tool | FPV Latency, first build | FPV Latency now |
|---|---|---|---|
| "On" flashes, first light | 16.6 ms (median) | 16.6 ms (median) | **20.0 ± 0.7 ms** (mean ± standard error) |
| Spread of "on" flashes | — | 6–22 ms | mostly 18–22 ms |
| Flashes paired / unmatched | 69 / 22 | 82 / 17 | 46 / 0 |

## What the recording showed, and what the analysis does about it
1. **The source screen changes in stages.** It jumps to about half brightness in 2–3 frames, sags, then climbs to full
   ~40 ms later; it fades out over ~40 ms. Counting each stage as a flash doubled the count and left many unmatched.
   *Fix:* steps of the same direction within 150 ms, with none of the other direction between, are one transition,
   measured from the first step's start to the last step's level. The old level is read before the ramp starts, not
   two frames before the steepest step (which moves around on a ramp), and flashes are matched on first light.
2. **The flash reflects on the goggles (glare).** The goggle square brightens by 7–19 levels within ~6 ms of the source,
   stalls, then the picture changes ~5 frames later. First light caught one or the other, which made the 6 vs 21 ms
   spread. *Fix:* first light is the start of the main climb: from the first frame past half-way, walk back while each
   frame still moved on from the one before; an earlier rise that stalled is flagged `glare` and not timed.
   *On set:* shield the goggles from the flashing screen.
3. **The goggles were overexposed in the video (254/255).** A change that starts in pure white stays hidden until it
   leaves it, so "off" flashes read ~16 ms late. *Fix:* `clipped` when the level a change starts from is at the limit
   (250 / 3); the headline then uses the other direction when most of one is clipped. *On set:* tap the goggles on the
   camera screen to meter on them.
4. **Frames are 4.2 ms apart.** *Fix:* the camera's exposure integrates light, so a frame part-way to the first level
   reached says how far into its exposure the change began: first light = frame time − fraction × exposure, for both
   signals. The app locks exposure to the full frame (ISO traded for time, so nothing falls between frames) and saves
   it beside each recording (`<video>.camera.json`). A test recovers a 17.3 ms delay to 0.5 ms from 240 fps frames.
5. **Timestamps come rounded.** .mov files often store 240 fps in 1/600 s ticks, a tick off at worst. *Fix:* when no
   frame was dropped, frames are spaced by the mean interval.
6. **Rolling shutter.** Rows are read top to bottom, up to a frame apart. Free placement is allowed; the results say
   how far the two squares are apart vertically and the most the figures may be off.

## Definitions
- **First light** (the headline): from the source's first light to the goggles' first light, both within their frame.
  Mean ± standard error over the flashes whose start isn't clipped.
- **Full frame**: from the source's first light to the goggles reaching their new level (Bardwell's definition). It
  includes the source's own settling time (`sourceSettleMs`), shown when it is more than two frames.
- **Average**: of the two.

## Recording well
Shield the goggles from the flash · meter on the goggles (no pure white) · a fast source if possible (a phone screen
or an LED, one step) · the patch flasher for cameras with auto exposure · squares at the same height · 20+ flashes.
