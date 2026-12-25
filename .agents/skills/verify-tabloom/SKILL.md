---
name: verify-tabloom
description: Verify Tabloom's Android app end to end on an isolated API 30 emulator. Use when changing playback or light paths, metronome, library/import, score editing/OCR review, follow-play practice, settings, or before shipping a Tabloom APK.
---

# Verify Tabloom

Tabloom is an offline-first Flutter Android guitar-tab player. Drive the installed release APK on the isolated Android emulator; unit and widget tests are useful guards but do not replace observing the real app. This skill was proved on 2026-12-25 by selecting a light path, looping playback, and pausing it through the helper below; see `features/README.md` for what is seeded but not yet proven. Run every command from the repository root.

## Launch

Prerequisites on the Windows host: PowerShell 5.1+, Flutter with Android tooling, an Android SDK reachable through `ANDROID_HOME` (or `ANDROID_SDK_ROOT`), and the API 30 default x86_64 system image. If the image is missing, install it with your SDK manager (for example `sdkmanager "system-images;android-30;default;x86_64"`), then accept its licence. The helper does not download system images. Hardware acceleration (WHPX/Hyper-V) is required to boot the x86_64 image.

```powershell
# One-time: create the repo-local AVD after the system image is installed.
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 bootstrap

# Normal start: build release APK, install, clear app data, and launch.
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 launch -Fresh

# Start is complete when the helper prints "Foreground app is ready."
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 doctor
```

`launch` calls `bootstrap` itself, so the first command is optional. Without `-Fresh`, app data (scores, settings, records) is preserved. Use `-SkipBuild` to reuse `build\app\outputs\flutter-apk\app-release.apk` and skip a potentially slow release build. On a clean start, the home tab shows `Morning Grain`, `00:00` and `00:24`, `78 BPM`, `匀速横扫 · 调整`, and the bottom tabs `演奏`, `曲库`, `跟弹`, `设置`. Always use the helper rather than a personal emulator: it owns only the AVD `tabloom_verify_api30` in `.verify/avd` and serial `emulator-5556`; it refuses to clean up an AVD with a different identity.

## Doctor

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 doctor
```

`doctor` is a read-only preflight. Every line must be `[PASS]`, the final repository line must name `D:\Universal\tabloom` (or the checkout you are in), and the exit code must be 0. It checks PowerShell, the Android SDK, adb, Flutter, the API 30 image, `emulator.exe`, the isolated AVD, a device in `device` state, the AVD identity, completed boot, installation of `com.tabloom.app`, and the evidence directory. Missing-image or pre-bootstrap failures are expected before `launch`; fix those before driving. `doctor` needs the device to be booted, so run it after `launch`, not before.

## Drive

Use `.verify`-only artifacts and never edit app data directly to make a UI claim. The helper wraps adb and an on-device UI Automator dump:

```powershell
$v = '.\scripts\tabloom-verify.ps1'
powershell -NoProfile -ExecutionPolicy Bypass -File $v dump
powershell -NoProfile -ExecutionPolicy Bypass -File $v screenshot .verify\screen.png
powershell -NoProfile -ExecutionPolicy Bypass -File $v tap '曲库'
powershell -NoProfile -ExecutionPolicy Bypass -File $v tap-at 840 592
powershell -NoProfile -ExecutionPolicy Bypass -File $v scroll down 1
powershell -NoProfile -ExecutionPolicy Bypass -File $v type 'My Run'
powershell -NoProfile -ExecutionPolicy Bypass -File $v back
powershell -NoProfile -ExecutionPolicy Bypass -File $v wait 2
powershell -NoProfile -ExecutionPolicy Bypass -File $v audio
powershell -NoProfile -ExecutionPolicy Bypass -File $v evidence playback-light\07-extra
powershell -NoProfile -ExecutionPolicy Bypass -File $v cleanup
```

- `dump` prints `<label> @ (center-x, center-y) widthxheight click=True/False class`. Prefer labels from a fresh dump; a tap by label is case-insensitive substring matching and prefers an exact clickable node, then a clickable ancestor, then an adjacent Switch/CheckBox. Parent rows often merge labels, so verify which point helper reports.
- Use `tap-at` only after taking a screenshot and reading the target on the 1080x1920 screen. Verified workarounds: the light-path pill at `840 592` on a fresh home screen, and the library top-right add button at `970 285`. After scrolling or changing scores those coordinates no longer apply.
- `type` accepts only ASCII letters, digits, spaces, `. _ @ -`; tap/focus a text field first (for example `tap '粘贴六线谱'` taps the merged text-area row). Chinese text can be filled with built-in controls such as `填入示例` or entered manually; `tap-at` plus a non-ASCII IME is not part of this helper.
- `scroll down|up [n]` swipes vertically. There is no drag or horizontal-swipe command; for a slider or a horizontally clipped chip, take a screenshot, read its position, and invoke `adb -s emulator-5556 shell input swipe ...` yourself, then re-dump to verify the value. Do not guess coordinates across screens.
- `evidence` saves a screenshot, then a fresh UI dump, audio track states, a logcat tail, and `meta.txt` in `.verify\evidence\<name>`. A UI dump can take 20-40 seconds or time out on animated/live screens. The screenshot and dump are therefore not from the same instant: compare like-for-like state (for example both show `暂停`), and use `meta.txt` timestamps plus audio/logcat when timing matters. Never mistake a stale dump for current state; the helper removes its old on-device dump before each capture.
- Drive one state change at a time. After a tap, `dump` or `screenshot` to confirm the transition before the next uncertain action. When a label is merged into a large parent, `tap` can press the parent's center; use the verified coordinate workaround or a different visible leaf. If `tap` reports no visible node, scroll or capture a screenshot instead of replaying.
- Check persistence by using `launch -SkipBuild` without `-Fresh`, then re-entering the screen. `cleanup` keeps app data in the AVD cache, so an unfresh run can start with earlier scores and settings. For a reproducible run, begin with `launch -Fresh` or `launch -SkipBuild -Fresh`.
- The baseline has two seed scores (`Morning Grain`, `Slow Tide`) and `0 份待校对`. A text-import smoke check on 2026-12-25 added `午后练习` and moved the count to 3; this is why fresh data matters.

## Evidence

The helper writes `.verify\evidence\<feature>\<stage>\`: `screen.png`, `ui.xml` (or `ui-error.txt` when a dump times out), `audio.txt`, `logcat-tail.txt`, and `meta.txt`. Use a stage name that says what changed, such as `01-home`, `03-diagonal-saved`, `06-paused`. `.verify/` is git-ignored: never commit evidence, and never erase a previous evidence set to make a later run look clean. Keep the run directory and cite exact stages in your report.

For each user-visible claim capture the precondition (`launch -Fresh` or an explicitly described prior state), the action you took, and the resulting observable state. A claim about sound needs both app UI state and `audio.txt` showing an AudioTrack `started`/`paused`; `dumpsys audio` cannot prove timbre, pitch, or audibility. A persistence claim needs a re-entry or `launch -SkipBuild` check. A round-trip claim needs the saved item visible again after leaving and returning. If a precondition cannot be met (for example no acoustic input or an unhandled system file picker), record the attempted command, the blocker, and the missing evidence; do not call that path verified.

The assembled proof is `.verify\evidence\playback-light\`: `01-home`, `02-light-path-sheet`, `03-diagonal-saved`, `04-playing-loop`, `05-after-24s-loop`, and `06-paused`. In the two loop stages the UI dump shows `暂停` with the time advancing across the 24-second boundary (`00:24 / 00:24` in the first capture's dump to a later `00:16 / 00:24`), and `audio.txt` reports the AudioTrack `started`; the final stage shows `播放` and the AudioTrack `paused`. Screenshot and dump instants differ because `evidence` is serialized; read `meta.txt`. Other feature files are seeded from the source and lighter smoke checks; `library-import.md` includes a verified text-import flow, but only playback/light has a complete evidence set.

## Cleanup

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 cleanup
```

Run cleanup after capturing evidence, even if a step failed. It stops only the helper-verified `tabloom_verify_api30` on `emulator-5556`; it does not delete `.verify\evidence`, logs, or the AVD cache. Do not use a blanket `taskkill` or stop other emulators. Leave evidence untouched for review. Only if you deliberately need to recreate the scratch AVD, first confirm its exact path under the repo's `.verify\avd` and remove that cache after cleanup; this is never required just to finish a verification run.

## Helpers

The source of truth is `scripts/tabloom-verify.ps1`; run it with `help` to list current commands. It finds adb and the emulator through `ANDROID_HOME`/`ANDROID_SDK_ROOT`, installs and launches the release APK, and records evidence. Commands are `help`, `bootstrap`, `doctor`, `launch [-SkipBuild] [-Fresh]`, `screenshot <path>`, `dump`, `tap <label>`, `tap-at <x> <y>`, `scroll <down|up> [n]`, `type <ascii-text>`, `key <name|keycode>`, `back`, `wait [seconds]`, `evidence <name>`, `audio`, and `cleanup`. It sets up the repo-local AVD and never installs Android system images. The per-feature driving recipes live in `.agents/skills/verify-tabloom/features/`; update a feature file when you change its UI labels or behavior, and validate the updated skill once before relying on it.
