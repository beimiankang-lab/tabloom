# Playback and light paths

Playback turns the active guitar-tab score into a moving vertical light, a scrolling tab view, and locally synthesized guitar audio. The score's BPM and time signature drive both the audio timeline and the light; the user can change the transport state, loop the score, adjust tempo, pick or draw the path the light takes across the page, and shift the light earlier or later in settings. This was the feature used to prove the skill end to end.

## Sub-features

- **playback-transport** — `播放` starts the active score; `暂停` pauses it; `回到开头`, `上一小节`, and `下一小节` reposition the timeline. The elapsed/total time, scrolling tab, light, and native audio follow the same transport.
- **loop** — `循环` toggles repeat for the full score. It has no label change; the loop button on the transport bar turns amber when active.
- **tempo-control** — the home tempo area steps BPM with the minus/plus controls (30–300 range) and sets tempo by tapping `TAP`; BPM changes are reflected in timing and persisted for the score.
- **light-path-presets** — the light-path pill opens `光线轨迹` with four choices: `匀速横扫`, `斜向光束`, `波浪起伏`, `我的轨迹`. Selecting a preset and pressing `保存这条轨迹` updates the home pill and persists the choice.
- **light-path-custom** — `我的轨迹` shows a draggable node canvas. Users can add up to 12 nodes, drag them, undo the last node, reset to the default, and save. Time still advances at score speed; only the light's route on the page changes.
- **light-offset** — `设置` → `光线相位偏移` shifts the light from -250 ms (earlier) to +250 ms (later) without changing audio or playback speed. The value is shown in ms and persisted.
- **open-score** — selecting a card in `曲库` makes that score active and returns to `演奏`; the transport, title, BPM, and pill then describe the selected score.

## How to get to it (user POV)

On a fresh launch the app opens on the `演奏` tab with `Morning Grain` active. The large light pill below the score preview reads `匀速横扫 · 调整`; tapping it opens the `光线轨迹` sheet. Use the transport row (previous measure, loop, play/pause, back-to-start, next measure) to drive playback; scroll down from the top for the tempo controls and quick-action cards. Switch scores from the `曲库` tab and adjust the light phase from `设置`. A trace of the current path is shown over the rendered six-line tab in the preview, with the horizontal time cursor continuing under the light path.

## Driving it with verify-tabloom

All commands are from `D:\Universal\tabloom`. Start from a clean baseline and save into a fresh run directory so the original proof set is not overwritten.

1. **Open and inspect the baseline.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 launch -Fresh
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence playback-light-run2/01-home
   ```
   Expect the screenshot to show the light at the start of the preview, and the UI dump to include `Morning Grain`, `00:00 / 00:24`, `78`, `BPM`, `匀速横扫 · 调整`, and the `播放` button.

2. **Select and save the diagonal light path.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap-at 840 592
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 dump
   ```
   The sheet must expose `光线轨迹`, `匀速横扫`, `斜向光束`, `波浪起伏`, `我的轨迹`, and `保存这条轨迹`. Then:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '斜向光束'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '保存这条轨迹'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence playback-light-run2/03-diagonal-saved
   ```
   Expect the sheet to close and the home pill to read `斜向光束 · 调整`. The light in the screenshot should now be tilted.

3. **Prove looped playback and pause.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '循环'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '播放'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 wait 2
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence playback-light-run2/04-playing-loop
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 wait 27
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence playback-light-run2/05-after-24s-loop
   ```
   In the first evidence the transport button must say `暂停`, the screenshot should show the loop icon amber (tapping `循环` itself does not change any dump text), and `audio.txt` must contain an AudioTrack entry whose state is `started`. In the second evidence, read `meta.txt`: after more than 24 seconds of wall clock the transport must still say `暂停`, still report `started`, and show a score time still inside `00:00–00:24` or the next pass. This pairs elapsed time, UI state, and audio, rather than relying on one dumpsys line.

4. **Pause and verify both signals change.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '暂停'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence playback-light-run2/06-paused
   ```
   The dump must contain `播放` and no `暂停` button; `audio.txt` must report the app's AudioTrack as `paused`. This transition is what distinguishes a real pause from a screenshot of the initial screen.

5. **Verify path persistence.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 launch -SkipBuild
   ```
   Re-open the home snapshot (`evidence playback-light-run2/07-relaunched`) and confirm the pill still says `斜向光束 · 调整`. Do not use `-Fresh` for this check; it clears the saved route. On a fresh baseline the next step, `tap-at 840 592`, is valid again; after any scrolling, take a screenshot before tapping coordinates.

6. **Seeded paths not part of the assembled proof.** `tap '快一点'`/`tap '慢一点'` do not resolve through the UI dump in the current build (the icon tooltips are not exposed there); after scrolling the tempo row into view, take a screenshot and tap its minus/plus controls directly to verify the BPM value changes. `tap 'TAP'` followed by timed taps changes BPM but is inherently timing-dependent. For a custom route, open the sheet and tap `我的轨迹`; dragging nodes requires a non-helper swipe after reading the screenshot. For offset, open `设置`, scroll to `光线相位偏移`, drag the slider via `adb -s emulator-5556 shell input swipe`, then re-enter `设置` or relaunch to verify the displayed ms value. The source supports these paths; no full evidence set is claimed for them yet.

## Gotchas

- The home light pill's accessible label can be merged into the preview card, so `tap '斜向光束 · 调整'` may hit the card center instead of the pill. The verified fresh-screen workaround is `tap-at 840 592`.
- Changing to `斜向光束` changes only how the light travels across the page, not the audio time. The time cursor stays horizontal at score speed. Do not report timing changes as a light-path bug unless audio and tick are also wrong.
- The loop button has no `aria-pressed`-style label in the UI dump; confirm it from the amber icon in a screenshot, then prove the behavior by observing playback past the total duration.
- `AudioTrack started` alone is not proof that sound is still progressing: a finished track can remain allocated. Pair it with the UI transport label and score time. Likewise, this host has no calibrated way to judge timbre from `dumpsys`; audio claims are state claims, not audibility claims.
- `evidence` and UI dumps are slow (often 20–40 s per dump). A screenshot taken at 00:11 can coexist with a dump at 00:24; that is why each stage has `meta.txt`. Give the emulator time after starting playback, and do not assert an exact frame/beat match between screenshot, dump, and audio.txt.
- A plain `launch` without `-Fresh` preserves the selected light path, tempo, and imported scores. Use `-Fresh` whenever the test depends on `Morning Grain`/`匀速横扫` being the baseline.
- The light-offset slider has no helper drag command. Do not assume arbitrary `tap-at` coordinates hit a slider; capture a screenshot and read the slider bounds from the dump first.
