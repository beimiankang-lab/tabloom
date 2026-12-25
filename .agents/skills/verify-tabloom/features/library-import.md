# Library and score import

The library is the local shelf for the two seed scores and everything the user imports or writes. It supports selecting the active score, filtering/searching, editing or removing a score, and opening a three-mode import flow: local PDF/image OCR into a draft, pasting six-line text tab into an editable draft, or creating a blank score from scratch. Scores live only in app data on this device.

## Sub-features

- **score-selection** — tapping a library card selects it as the active score, shows `正在练`, and returns to `演奏` with that score loaded.
- **filter-search** — filter chips `全部`, `原创`, `导入 / 手编`, `待校对`, plus the search field `搜曲名、作者、调性或和弦…`. Empty results read `没有找到这份谱` / `换个关键词，或清除筛选看看。`
- **card-menu** — each card exposes `Show menu` with `校对 / 编辑曲谱`, `标为已校对` when the score is unconfirmed, and `移出曲库`. Removal asks for confirmation and keeps practice records.
- **text-tab-import** — the `文本六线谱` tab inserts a sample via `填入示例`, parses six string lines separated by `|` into an editable draft at the nearest sixteenth, and opens `校对曲谱` for review. Parsing is intentionally a draft, not a guarantee of original rhythm.
- **blank-score** — the `从空白写` tab takes title/author/tempo/key/count fields and creates a new editable score.
- **document-ocr-draft** — the `文档识谱` tab picks a local PDF or image and runs on-device OCR/page rendering into a reviewable draft. The UI warns that photo/scan curves, arrows, slap marks, and rhythm may need manual correction, and a purely typeset image may yield no recoverable six-line tab. Files are not uploaded.

## How to get to it (user POV)

Tap the `曲库` bottom tab. A fresh library shows `2 份曲谱 · 0 份待校对` with `Morning Grain` (78 BPM, 4/4, G, 8 bars, `原创指弹练习`) and `Slow Tide` (68 BPM, 4/4, G, 8 bars, `原创扫弦练习`). The top-right plus button opens `导入与新建`; the same destination is reachable from the floating add button on an empty library. The add page has tabs `文档识谱`, `文本六线谱`, and `从空白写`. Each card's overflow button is labelled `Show menu` in the accessibility tree.

## Driving it with verify-tabloom

1. **Inspect the fresh library.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 launch -Fresh
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '曲库'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence library-run/01-library
   ```
   Expected dump: `2 份曲谱  ·  0 份待校对`, filter chips, both seed cards, and `Show menu` buttons.

2. **Select another score and confirm the home tab follows.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap 'Slow Tide'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence library-run/02-selected-slow-tide
   ```
   Expect to be on `演奏` with `Slow Tide` and `68 BPM`; returning to `曲库` shows its card marked `正在练`. If the helper's label match chooses a text child instead of the card, confirm the reported tap point is inside the card and retake the dump.

3. **Text-tab import round trip (smoke-verified on 2026-12-25).**
   From `曲库`:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap-at 970 285
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '文本六线谱'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '填入示例'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '解析成可校对草稿'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 dump
   ```
   Expect `校对曲谱`, title `午后练习`, author `待补充`, `78`, `C`, `0`, `4`, `4`, `待确认的提示 | 1 条未处理`, and buttons `预览曲谱` / `保存修改`. Then:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '保存修改'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 back
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence library-run/03-text-import-saved
   ```
   Expect `3 份曲谱 · 1 份待校对` and a new `午后练习` card marked `正在练`, `文本六线谱导入`, `2 小节`, `4/4`, `C`, `1 处待校对`. Re-enter the app without `-Fresh` (`launch -SkipBuild`) to prove the import survives relaunch. End with `launch -Fresh` to restore the two-seed baseline if later steps depend on it.

4. **Search, filters, menus, and deletion.**
   `tap '导入 / 手编'` should leave only imported/written scores; `tap '待校对'` should show `午后练习`; `tap '全部'` restores both seed scores plus the third. Tapping `待校对` when empty yields `没有找到这份谱`. To open a specific card's menu, use its `Show menu` coordinate from the dump (there are multiple identical `Show menu` nodes; the helper picks the first match). Menu labels are `校对 / 编辑曲谱`, `标为已校对`, and `移出曲库`. Removing a score shows a confirmation whose message is `这份曲谱会从本机曲库删除，练习记录会保留。此操作不能撤销。` and a confirm button `移出曲库`; after confirming, the card disappears and a toast reports `已移出曲库`. Verify by returning to the library and relaunching without `-Fresh`.

5. **Blank-score flow (seeded, not in the assembled proof).**
   From `导入与新建`, `tap '从空白写'`. The tab shows fields for `曲名 *` and defaults `84`, `C`, `4`, `4`, `4`, plus `建立空白曲谱并开始编写`. Inspect the dump to identify the clickable EditText nodes, focus the title, `type 'VerifyRun'`, then scroll if needed and tap the create button. The app should open an empty `校对曲谱` with the chosen metadata; save it and check a new `手编曲谱` card in `曲库`. Avoid Chinese title entry through `type`; use ASCII or a manual IME.

6. **Document OCR draft (requires a system file picker; not covered by the helper).**
   The `文档识谱` tab's `从本机选择文件` launches the Android document picker, which is not a Flutter semantics page. Prepare a PDF you are allowed to process (for example `.verify\sample.pdf`), push it to the emulator with `adb -s emulator-5556 push .verify\sample.pdf /sdcard/Download/sample.pdf`, then drive the picker manually or via UI Automator if necessary. After choosing a PDF the app should expose `上一页`, `下一页`, `重选`, page rendering, OCR progress/result (`已生成可校对草稿：…`), and `打开校对草稿`. The number of pages and OCR text depend on the fixture. Do not claim OCR success from having opened the picker; the resulting draft must be inspected in the editor and OCR remains advisory.

## Gotchas

- `Show menu` is the default accessibility label for every card overflow button; multiple nodes match. `tap 'Show menu'` acts on the first match in reading order, not necessarily the card you meant. Read the dump, then use `tap-at` with that card's menu coordinates.
- The top-right add button has no stable label visible in the UI dump; use the verified coordinate `tap-at 970 285` from the `曲库` tab's top position. The `导入或新建` text label belongs to the empty-state button, not the plus.
- `导入与新建` has content that scrolls. Text import's `解析成可校对草稿` is below the text area; `tap` can find it only after a dump shows it, so scroll if the dump is missing controls.
- Saving an edited draft is not the same as confirming it: the new card still shows `待校对` until the user reviews it and chooses `标为已校对` from the card menu. Draft status propagates to `跟弹` warnings.
- Imported or edited scores survive `launch -SkipBuild` and `cleanup` (the AVD cache keeps app data); only `launch -Fresh` clears them. A screenshot after saving can show a transient snackbar, but the library card itself is the durable evidence.
- The app's `文本六线谱` parser is a draft aid: it quantizes fret digits and common H/P/S markers to nearby sixteenths, not a faithful rhythm transcriber. Do not report a draft's rhythm mismatch as a parser regression unless the source format promised otherwise.
- Document OCR needs the Android picker and on-device files; it is deliberately outside the current helper automation. Never fake a file selection through internal storage writes; use the real picker when validating this path.
