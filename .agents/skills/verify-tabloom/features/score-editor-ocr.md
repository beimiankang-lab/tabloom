# Score editor and OCR review

`校对曲谱` is the correction surface for imported text, OCR drafts, and hand-entered blank scores. It lets the user review draft warnings, set metadata, add measures and note events, edit chord/technique details, inspect the score preview or original page, and save the corrected score. This is where the app's "AI/OCR gives a draft, human confirms it" rule is enforced.

## Sub-features

- **draft-review** — unconfirmed imported/OCR scores display a `待确认的提示` panel with unresolved warning count and a reminder to verify string, fret, rhythm, and H/P/S marks before follow-play. Saving retains a draft until the user marks it reviewed from the library.
- **metadata-edit** — fields `曲名`, `作者 / 演奏者`, `BPM`, `调性`, `变调夹`, `每小节拍数`, and `拍的时值`; changing the time signature recomputes measure boundaries.
- **measure-and-event-edit** — `加一小节` appends a measure; `添加事件` opens an editor with `事件类型`, `起点`, `时值`, `技法`, and for strums `扫弦方向`; `加入这个小节` / `更新事件` commit the event. The UI is intended for numeric editing and the chord library.
- **preview** — `预览曲谱` renders the draft for a before-save check; the page header reports `有未保存的修改` after edits and `改到顺眼，再按下保存`.
- **save** — `保存修改` persists the score to the local library, emits `已保存到本机曲库`, and returns; an entry remains `待校对` until library menu confirmation.
- **page-review** — for OCR-imported scores `看原谱` shows the referenced page image; the scan flow offers `上一页` / `下一页`, `重选`, and `重新识别这一页` when reviewing/redoing a draft.

## How to get to it (user POV)

From `曲库`, tapping a card's `Show menu` → `校对 / 编辑曲谱` opens that score in `校对曲谱`. Imported text/OCR flows also land here automatically; from `导入与新建` → `文本六线谱` → `解析成可校对草稿`, the sample becomes `午后练习` in the editor. The first screen section is `基本信息`; after it comes the warning card, preview, and measure/event cards; `保存修改` is fixed near the bottom.

## Driving it with verify-tabloom

1. **Reach the editor through the deterministic sample import.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 launch -Fresh
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '曲库'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap-at 970 285
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '文本六线谱'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '填入示例'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '解析成可校对草稿'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence editor-run/01-draft-open
   ```
   Expect `校对曲谱`, `改到顺眼，再按下保存`, the metadata values `午后练习`, `待补充`, `78`, `C`, `0`, `4`, `4`, the warning `待确认的提示 | 1 条未处理`, and buttons `预览曲谱` / `保存修改` / `看原谱` (where applicable).

2. **Edit metadata using focus plus ASCII input.**
   The numeric BPM node is a clickable EditText labelled `78`. From the current node, tap `78`, clear its one or two digits with repeated `key delete`, then type an ASCII value:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '78'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 key delete
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 key delete
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 type '90'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 dump
   ```
   Expect `90` in the BPM field and the title area to indicate unsaved changes when scrolled into view. `tap` may match other numeric nodes on this screen; verify the returned tap point from the dump is the BPM field (x≈232, y≈819 on the stock layout) and otherwise use that point with `tap-at`. To change the title, focus its current text (`午后练习`), delete the characters (or clear with adb key events), then `type 'VerifyRun'`; `type` rejects Chinese characters. After any edit, `dump` before saving.

3. **Preview and save the draft.**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '预览曲谱'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 screenshot .verify\editor-preview.png
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 back
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 tap '保存修改'
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 back
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\tabloom-verify.ps1 evidence editor-run/02-saved-library
   ```
   The preview should render the light path/timeline and notes; its screenshot is inspection evidence. After saving and returning, the library should contain the score with the edited BPM/title and still `待校对`. Relaunch with `launch -SkipBuild` and re-open its editor to confirm persistence.

4. **Add a measure and an event (seeded interaction).**
   In the editor, scroll until `加一小节` is visible and tap it; dump before/after to confirm a new measure section appears. Scroll to a measure's `添加事件`, tap it, then inspect the event sheet. The sheet includes event type choices, `起点`, `时值`, `技法`, `扫弦方向` for strums, and action `加入这个小节` (or `更新事件` when editing). Use the dump for fields and choices; enter ASCII/numeric values by focusing fields as above. After committing, confirm the event appears on the measure and that the page shows unsaved changes; scroll to `保存修改` and capture the resulting library card. This detailed add/edit path is not yet part of the assembled proof—report it as seeded until evidence is saved.

5. **Mark the score reviewed.**
   On `曲库`, use the specific card's `Show menu` → `标为已校对`. The card's review badge should clear and the count under the library title should fall. A follow-play visit should then lose the `草稿谱，先校对` warning. This transition is distinct from `保存修改`.

## Gotchas

- `保存修改` does not silently promote a draft to confirmed; `标为已校对` is a separate library-menu action. The `待校对` badge and warning count can persist after a successful save by design.
- There is no helper command for typing into a field by label. `type` sends text to whatever already has focus and accepts only ASCII `[A-Za-z0-9 ._@-]`. First tap the specific EditText node from the dump (or its exact screenshot point), clear existing digits, then type. `tap '78'` can match multiple text occurrences if they are visible; inspect the helper's reported coordinates.
- Reordered list content after adding measures/events shifts coordinates. Take a fresh screenshot/dump after every structural edit; never reuse earlier points.
- `预览曲谱` is a visual draft check, not a separate published score. Pressing `back` must return to the editor with edits intact. If you continue directly to save without leaving, capture the saved card to prove persistence.
- The OCR `看原谱` path depends on a file chosen through the system picker and a successfully saved draft. It cannot be reached from the text sample the same way; use a real OCR fixture through `library-import.md` for that path.
- Unresolved warnings are intentionally visible and must not be treated as bugs by themselves. Assert that they exist, are counted, and are removable through the review flow; only a wrong count/content for a known fixture is a defect.
