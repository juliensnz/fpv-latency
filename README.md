# FPV Latency

A small iPhone app that measures the glass-to-glass latency of an FPV video link, capture included. It follows the
method of Joshua Bardwell's [fpv-latency-tool](https://github.com/joshuabardwell/fpv-latency-tool) (a desktop app that
analyses a slow-motion video, MIT per its `pyproject.toml`); no code is copied from it, the method is reimplemented in Swift.

## Use
1. Show a hard black/white flash (1 Hz) to the FPV camera: an LED, a monitor, the app's **Flasher**, or the web flasher
   at <https://juliensnz.github.io/fpv-latency/> on any phone, tablet or computer (the app's share button sends that link).
2. **Record**: frame the flashing source and the goggle screen side by side, left and right (the sensor reads rows top to
   bottom, so stacking them adds rolling-shutter skew). The camera picks its highest frame rate (240 fps on recent
   iPhones), turns off stabilisation, HDR and low-light boost, meters for 1.5 s then locks exposure (never longer than
   one frame), ISO, focus and white balance. Tap the preview to meter again on a point. Record ten flashes or more.
3. Draw the **Source** and **Goggles** regions on the frame, then **Measure**.

Each flash gives three figures, all measured from the source's first light: **first light** (first frame where the goggles
leave their old level), **full frame** (first frame at the new level) and their **average**. Resolution is one frame
(4.2 ms at 240 fps). Times come from the frames' timestamps, not the container's frame rate.

## How it measures (`Sources/LatencyCore`)
The method, its definitions and the lessons from real recordings are in `METHOD.md`.

- `BrightnessReader`: mean luma of each region per frame (one AVAssetReader pass).
- `Transitions`: steps of at least `delta` between frames (default 10 % of the signal's range, at least 5); a run of
  steps becomes one transition at its steepest step.
- `EdgeCharacterizer`: per transition, the levels before and after (medians of up to 24 frames, 2 frames of guard), a
  robust noise estimate (MAD, floored by the noise pooled over the whole signal), a band of 3σ (at least 2 % of the step,
  0.5 grey level); first light walks back from the transition while past the band, full frame walks forward to the new
  level. Flags: low SNR, ambiguous, slow ramp, drifting level.
- `LatencyAnalyzer`: pairs each source transition with the next display transition of the same direction, rejected
  beyond half the flash period; summary mean, median, min, max.

## Build and test
- `swift test` (from this folder): the analysis.
- `swift run latency-cli <video> <x,y,w,h> <x,y,w,h>`: analyse a video on the Mac (regions as fractions of the frame).
- `scripts/push-to-phone.sh`: build, install and launch on the connected iPhone (set `DEVELOPMENT_TEAM` in `project.yml` to yours). `xcodegen generate --spec project.yml`
  makes `FPVLatency.xcodeproj` (not committed).

Recordings are in the app's Documents (Files app › On My iPhone › FPV Latency), with the regions and the brightness
read beside each one. English only for now.

The web flasher is `docs/index.html` and the privacy page `docs/privacy.html`, served by GitHub Pages from `docs/`.

## App Store
`fastlane archive` signs the App Store build, `fastlane upload` sends it to TestFlight (`fastlane beta`: both), `fastlane
metadata` uploads the listing (`store/metadata`) and screenshots (`store/screenshots`, 6.9" iPhone, landscape). They use an
App Store Connect API key from `~/.appstoreconnect/overlap.env`. The screenshots show demo recordings made by
`scripts/make-demo-video.swift`; the icon is drawn by `scripts/make-icon.swift`.

## Licence
GNU Affero General Public License v3.0 (`LICENSE`). Part of [OverLap](https://overlapfpv.com).
