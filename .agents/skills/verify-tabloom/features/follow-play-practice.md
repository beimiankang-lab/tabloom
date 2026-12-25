# Follow-play practice

`跟弹` listens through the device microphone while the user plays the active score, compares detected pitch onsets with score targets, and produces feedback on accurate notes, late notes, missed notes, and wrong pitches. It also offers a local microphone pitch test (`麦克风音高测试 · 先调准弦`) for tuning strings. Analysis is local; audio is not uploaded or saved. This feature is advisory—not a replacement for a teacher—and most scoring assertions need a controlled audio input or careful manual check.

## Sub-features

- **score-readiness** — uses the active score and shows its target-note count, `麦克风只在本机分析`, and for an unconfirmed draft the `草稿谱，先校对` chip plus a warning. The start button still appears; the UI does not silently treat a draft as confirmed.
- **microphone-test** — `麦克风音高测试 · 先调准弦` with `听一下` / `关闭`; after permission is granted it shows detected pitch while a single string is plucked. Only microphone activity from this control or starting practice.
- **count-in-and-run** — `开始跟弹 · 预备 4 拍` requests microphone permission, runs a four-beat count-in (`预备拍 n / 4`, with `取消预备拍`), then enters the live session. While running the main button reads `结束并结算`.
- **results** — ending a session grades targets into `很准`, `跟上`, `漏音`, `偏差音`, and shows `最高连击`; `收起结果，再练一次` resets to idle. The advice copy distinguishes timing from wrong-note feedback.
- **record-save** — results can be saved as `保存这次练习记录` → `已记入练习记录`; `设置` → `跟弹结束后自动记录` changes whether it is automatic. Saved sessions contribute to settings counts and are viewable/clearable there.
- **abort/cleanup** — cancelling count-in returns to idle without a false result; backgrounding or leaving the page stops microphone capture; dialog/errors surface when permission is denied or no mic is available.

## How to get to it (user POV)

From the bottom tab bar choose `跟弹`. The screen shows the active score's title and target note count, a readiness/notice card, the microphone pitch test for tuning, and the primary start button. A fresh account has `Morning Grain` as the active score and a microphone permission prompt on first start. A draft imported via `文本六线谱` must be reviewed; until then it carries `草稿谱，先校对`. Settings under `设置` control guidance visibility, tolerance, haptics, auto-record, and record clearing.

## Driving it with verify-tabloom

Normal UI flow with the installed release APK:

1. **Open the practice screen and inspect the baseline.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 launch -Fresh
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '跟弹'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence practice-run/01-idle
   ```
   Expect `跟弹纠错`, a target count (for the seed score, `N 个目标音`), `麦克风只在本机分析`, `开始跟弹 · 预备 4 拍`, and `麦克风音高测试 · 先调准弦` / `听一下`.

2. **Grant microphone permission.**
   The first run shows Android's runtime dialog (not Flutter semantics). Accept it once on the dedicated AVD via the visible system dialog (for example `adb shell pm grant com.tabloom.app android.permission.RECORD_AUDIO` before launching, or tapping Allow after reading the dialog screenshot). If you tap `开始跟弹` while the dialog is open, wait for and answer the system dialog, then re-dump the app; do not retap blindly. After grant, `dump` should show the count-in state.

3. **Start, cancel, and start again.**
   With permission granted, `tap '开始跟弹 · 预备 4 拍'`. While the pre-roll runs, the button area reads `预备拍 n / 4` and offers `取消预备拍`; `tap '取消预备拍'` must return to idle with no result screen. Start again and wait about four beats at the score tempo, then confirm the main button becomes `结束并结算` and `取消预备拍` is gone. This proves the count-in state machine without needing any playing skill.

4. **End with no input and inspect a deterministic negative result.**
   After entering the running state, wait for the score to advance with no microphone input (no external sound routed into the emulator), then `tap '结束并结算'`. The result screen should include `很准`, `跟上`, `漏音`, `偏差音`, `最高连击`; with silence the honest outcome should be mostly/all missed notes rather than high accuracy. `evidence practice-run/02-silent-result` captures the screenshot and UI dump. `tap '保存这次练习记录'` should change to `已记入练习记录`; go to `设置` and inspect the practice-record count after scrolling. This is a valid negative test; exact counts depend on the score and timing.

5. **Positive/audio-dependent paths need a controlled input; not covered automatically.**
   To prove correct-note, wrong-note, or timing feedback, feed a known clean tone sequence into the emulator microphone (host audio routing or emulator virtual mic) while running the matching active score, or play the score's reference notes close to the device. A suitable fixture is a single-note score rather than the polyphonic seed. Vary one input at a time (correct pitch on time, correct pitch late, wrong pitch, silence) and compare the visible per-target feedback/result buckets; record the audio fixture and timestamps with the evidence. If you cannot supply/verify microphone input on this host, report those paths as not exercised instead of claiming scoring accuracy. The onboard unit tests for `PracticeEngine` and compiler timing are the fast guard for matching logic, but they do not replace this on-device check.

6. **Microphone pitch test.**
   On the idle practice page, `tap '听一下'` requests permission if needed and starts pitch analysis; play a single clean reference string close to the microphone. The card should display the detected note/pitch; `tap '关闭'` must stop the tuner (the button returns to `听一下` and microphone activity ends). `audio`/`dumpsys` is not a reliable proof of microphone capture; use the card's displayed reading, logcat errors, and the permission state. Without a controlled tone source, only the toggle and idle/error states are verifiable.

7. **Draft warning and settings interactions.**
   Import `午后练习` via the text-tab flow (`library-import.md`) and select it, then open `跟弹`; expect `草稿谱，先校对` and the warning paragraph, not a clean ready state. Mark it reviewed from the library menu to see the warning disappear. In `设置`, scroll to the `跟弹` section and toggle `显示目标音与和弦提示`, `触感反馈`, or `跟弹结束后自动记录` using `tap` on the title (the helper's sibling fallback targets the Switch); re-enter the page to verify persistence. Use `launch -Fresh` afterward to reset settings/records.

## Gotchas

- This host has no microphone and the emulator's virtual mic is not guaranteed to carry a usable guitar signal. Absence of a correct-note result after no input is expected, not evidence that pitch detection works. State explicitly which side of the audio path you exercised.
- Timing claims need a known input cadence; `wait` and adb round trips are far too coarse to certify an exact beat. Use the engine/unit tests for boundary math and on-device screen output for user-visible feedback. A silence run is a deterministic negative-path smoke check.
- `prep` text and controls update during count-in/running; dumps taken during animation can lag or time out. Re-dump after `等待` rather than assuming the tap failed. Never replay `开始跟弹` while a permission dialog or count-in is already active.
- Saving a session automatically depends on `跟弹结束后自动记录`; with auto-record enabled the result may already be saved when you reach the screen, so `保存这次练习记录` may be replaced by `已记入练习记录`. Check settings first if you need the manual-save state.
- A draft score is not blocked outright; it is flagged with a warning. Do not call the presence of the start button a bug. Conversely, do not claim scoring accuracy against a draft until its note/rhythm data has been reviewed.
- `Record` counts and settings live in app data and survive cleanup/relaunch; `-Fresh` is needed for repeatable baseline counts. Clearing records in settings has a confirmation and cannot be undone.
