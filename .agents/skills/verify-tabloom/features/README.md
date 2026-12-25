# Tabloom feature map

This is the seeded driving map for **verify-tabloom**. Each feature file covers one user-facing area of the installed Android app. Read it with `.agents/skills/verify-tabloom/SKILL.md`, which defines launch, evidence, and cleanup. Commands below run from the repository root with `powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 ...`.

## Start here

### Baseline and preconditions

- Host: Windows with PowerShell 5.1+, Flutter, an Android SDK (`ANDROID_HOME` or `ANDROID_SDK_ROOT`), adb, and the API 30 default x86_64 image. The isolated AVD is `tabloom_verify_api30`, stored under `.verify/avd`, and the helper uses only `emulator-5556`. API 26+ is the app's minimum; API 30 is the verified runtime. The first boot and a clean release build take several minutes.
- Run `launch -Fresh` for a clean baseline. This builds the release APK (omit `-SkipBuild` for a fresh build), installs `com.tabloom.app`, clears app data, and opens the first tab. With no data, the home screen shows `Morning Grain`, `00:00 / 00:24`, `78 BPM`, `4/4 拍`, and `匀速横扫 · 调整`; the library has two seed scores (`Morning Grain` and `Slow Tide`) and `0 份待校对`.
- `launch -SkipBuild` reuses the built APK but keeps app data. Use it to check persistence, then add `-Fresh` again to return to baseline. `cleanup` stops only the helper's AVD and preserves `.verify/evidence` and the AVD cache. Run `doctor` after every `launch` and require all checks to pass.
- The release APK is offline at runtime. Music is locally synthesized, document OCR is on-device, and the library/settings are local. Do not assert remote services or upload behavior.

### Driving conventions

- Use `dump` before choosing a label. `tap <label>` is case-insensitive substring matching and prefers an exact clickable node, then a clickable ancestor, then an adjacent Switch/CheckBox. A merged parent may be pressed at its center; use a screenshot-guided `tap-at` when the helper's reported point is wrong. Known verified points on a fresh 1080x1920 home screen are the light-path pill at `840 592` and the library add button at `970 285`.
- Take one action and capture its result before the next uncertain action. `evidence <feature/stage>` saves screenshot, UI dump, AudioTrack states, logcat tail, and `meta.txt`; screenshot and dump are serialized and can be tens of seconds apart. Compare compatible states and read `meta.txt` for wall-clock times. Animated screens can make UI dumps time out; use the screenshot plus `audio`/logcat then.
- `type` only sends ASCII letters, digits, spaces, `. _ @ -`; focus a field first with `tap` or `tap-at`. Built-in controls such as `填入示例` are the deterministic way to insert Chinese content. There is no helper command for dragging or horizontal swiping: read the screenshot and use `adb -s emulator-5556 shell input swipe ...`, then verify the resulting value with `dump`.
- `.verify/evidence` is ignored by git and is kept by `cleanup`. Never edit app storage directly or treat a widget/unit test as an on-device result.

### Evidence and reporting

- For each claim, record the precondition, exact helper action, and observed state. Include both app UI and AudioTrack/logcat where the claim involves sound; include a return/re-entry or relaunch check where persistence matters. If an entry point cannot be driven (system picker, acoustic input, off-screen gesture), report the attempted step and unmet precondition instead of calling it verified.
- **Complete proof set (2026-12-25):** `.verify/evidence/playback-light/` contains `01-home`, `02-light-path-sheet`, `03-diagonal-saved`, `04-playing-loop`, `05-after-24s-loop`, and `06-paused`. It proves selecting and saving `斜向光束`, starting looped playback, continuing past the 24-second duration boundary while the UI still shows `暂停` and AudioTrack `started`, and pausing with UI `播放` and AudioTrack `paused`. The UI dump and screenshot times differ; see the `meta.txt` in each stage.
- **Smoke-checked but not assembled as evidence:** text-tab import via `曲库` → add → `文本六线谱` → `填入示例` → `解析成可校对草稿` → `保存修改` → back; the library showed a third score `午后练习` with `1 处待校对`. Previous helper checks also exercised the metronome's start/stop transition. Re-capture these paths when they are the subject of a change.
- **Seeded from source, not yet proven with this skill:** custom hand-drawn light path and phase setting; standalone metronome persistence and all subdivisions; library search, filtering, document import, delete and review-state workflows; editor field/event edits and preview; follow-play microphone scoring and tuner. These files give the intended path and known selectors; treat their claims as unverified until you save new evidence.

## Features

| Feature file | What it covers | Primary entry point |
| --- | --- | --- |
| [playback-light-path.md](playback-light-path.md) | Play/pause/loop, tempo, light-path presets and customization, light phase offset | `演奏` tab, light-path pill, `设置` |
| [metronome.md](metronome.md) | Standalone tempo/beat/subdivision, accent, tap tempo, lifecycle | `节拍器` quick action on home |
| [library-import.md](library-import.md) | Library selection/filter/menu, text-tab import, blank score, document OCR draft | `曲库` tab and add button |
| [score-editor-ocr.md](score-editor-ocr.md) | Draft warnings, metadata, measures/events, preview, save, OCR page review | `校对曲谱` after add/import or card menu |
| [follow-play-practice.md](follow-play-practice.md) | Microphone follow-play, count-in, scoring, record saving, tuner | `跟弹` tab |

## Outside these five files

`设置` contains learning preferences (show guidance, haptics, auto-record), three calibration sliders (`光线相位偏移`, `跟弹判定偏移`, `时间容差`), timbre/volume/metronome options, data counts, reset/clear actions, and the privacy statement. `音色` is also reachable from the home quick-action card and opens a sound preview page. Verify these when changing settings or the native audio synthesizer; they do not have a dedicated feature file yet.

## Maintenance

Update the feature file whenever you change labels, layout, navigation, persisted state, or a documented limitation. Re-run the one mandatory proof flow after editing the skill or its helper. Use `/maintain-verification-skill` in a future session to refresh this map as the app evolves.
