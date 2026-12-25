# Metronome

The standalone metronome keeps time without needing a score or file import. It uses the same native sample-accurate click engine as in-score playback, supports 30–300 BPM, selectable beat patterns, subdivisions, an accented first beat, and tap tempo. While it is running, leaving the page stops it.

## Sub-features

- **open-and-read** — `节拍器` quick action opens a page showing the current tempo, a slider, and selectors for beat grouping, subdivision, and first-beat accent.
- **tempo-and-tap** — `减 1 BPM` / `加 1 BPM` step the tempo; the slider covers 30–300; `Tap 定速` derives BPM from successive taps.
- **meter-and-subdivision** — beat patterns `2/4`, `3/4`, `4/4`, `6/8`, `12/8`; subdivisions `1× 拍`, `2× 八分`, `3× 三连音`, `4× 十六分`.
- **accent** — `第一拍重音` toggles the accented first click.
- **run-lifecycle** — `开始打拍` starts the loop; while running the button reads `停下节拍器` and the page explains `正在打拍；离开此页会自动停下。` Pressing `停下节拍器`, going back, or disposing the page stops it.

## How to get to it (user POV)

Start on `演奏`, scroll down to the quick-action cards, and choose `节拍器` (the card subtitle reports whether in-score clicks are on, such as `随谱已开`). The page opens with the current in-memory metronome tempo and defaults. Use the controls down the page; leaving via the toolbar back arrow or Android back returns to `演奏` and must stop the click.

## Driving it with verify-tabloom

1. **Reach the page from a clean baseline.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 launch -Fresh
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 scroll down 1
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 dump
   ```
   Find `节拍器` and `随谱已开` in the dump; if not visible yet, scroll again. Then:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '节拍器'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence metronome-run/01-open
   ```
   Expect the `节拍器` app bar, a default around `100 BPM`, `拍号`, `细分`, `第一拍重音`, and `开始打拍`.

2. **Change tempo, meter, subdivision, and accent.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '加 1 BPM'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 dump
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '6/8'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '3× 三连音'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '第一拍重音'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence metronome-run/02-settings
   ```
   Expect BPM to increase by one, the selected chips to restyle, and the switch state to change. The click choice is an adjacent Switch; the helper's sibling fallback is intended to hit it when `tap` is given the text label. If a choice is horizontally clipped, take a screenshot and use an adb swipe on the selector before tapping.

3. **Start and verify it is actively running.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '开始打拍'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 wait 2
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence metronome-run/03-running
   ```
   The dump must show `停下节拍器` and the running sentence, not `开始打拍`; `audio.txt` should list an AudioTrack in `started`. A screenshot catches the animated beat indicator. (Live animation can make the UI dump time out; use the screenshot and audio/logcat in that case and retry the dump.)

4. **Stop explicitly.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '停下节拍器'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence metronome-run/04-stopped
   ```
   Expect `开始打拍` and the idle helper text to return; compare `audio.txt` with the running stage. The standalone metronome calls the shared stop path, so its AudioTrack should no longer be `started`.

5. **Leave while running, then return.**
   Start again with `tap '开始打拍'`, then `back`. From home, `audio` should not report the app AudioTrack as `started` (allow a short settle delay); re-enter `节拍器` and confirm the idle `开始打拍` button. This proves the page-dispose cleanup, not just the explicit stop button.

6. **Persistence and tap tempo are seeded checks.** The standalone values (`metroBpm`, meter, subdivision, accent) live in `AppController` memory in this build and are not written to the persisted settings store by `MetronomeScreen`; after a full app relaunch expect the previously saved defaults, not the values you adjusted here. To verify persistence behavior, use `launch -SkipBuild` without `-Fresh` and compare; do not call these values persistent. Tap tempo can be exercised with `tap 'Tap 定速'` plus two timed taps using separate `wait` commands, but its exact BPM depends on round-trip latency, so assert only that BPM remains in range and updates after taps.

## Gotchas

- The quick-action card reads `随谱已开`/`随谱已关` for the separate in-score metronome setting; it does not indicate whether this standalone page is currently clicking. Once inside, use the `开始打拍`/`停下节拍器` button and running sentence as the UI truth.
- Do not trust a prior dump to prove the metronome stopped: the page animates the beat and toggles text. Capture a fresh dump after stopping, and use `audio` only to corroborate. `dumpsys audio` cannot prove the click sound's timbre or volume.
- A timer, not the screenshot, drives the clicks. Serialized screenshots/dumps and emulator scheduling can make the captured pulse appear between beats; that is not a sync failure by itself.
- The beat/subdivision rows may place later options off-screen at 1080 px width. The helper has no horizontal swipe command, so inspect the screenshot and use `adb -s emulator-5556 shell input swipe` when required.
- Leaving the page is a cleanup trigger: `back` while running must stop the metronome. When you then reopen it, the standalone control should be idle again.
