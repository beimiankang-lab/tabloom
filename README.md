# Tabloom 谱光

一个本地优先的 Android 吉他谱播放器与练习搭档：在暖色纸面上用一束匀速移动的光带你读谱，用合成吉他和节拍器陪练，也可以自己写谱、导入六线谱或从 PDF／图片生成可校对的识谱草稿。

当前版本：**v1.0.0 首个公开预览**（Android 8.0+）。这是源码仓库；可安装的 APK 与校验值在 [GitHub Releases · v1.0.0](https://github.com/beimiankang-lab/tabloom/releases/tag/v1.0.0) 提供。

## 安装

- **APK**：[GitHub Releases · v1.0.0](https://github.com/beimiankang-lab/tabloom/releases/tag/v1.0.0) 中的 `Tabloom-1.0.0-android.apk`
- **系统**：Android 8.0（API 26）及以上
- 把 APK 传到 Android 手机，允许「安装未知来源应用」后安装即可。
- 本包是 **release 模式**但使用 Android debug 证书签名，适合本地安装试用；正式上架前请在 `android/app/build.gradle.kts` 换成自己的私有 release keystore，并妥善保留它。
- **校验值**：见同一 Release 的附件 `SHA256SUMS.txt`。

## 规格与版本

- **产品与工程规格**：[specs/0001-tabloom-v1.md](specs/0001-tabloom-v1.md)。这是 v1.0.0 的权威基线，记录用户故事、数据与播放契约、识谱边界、测试接缝和后续验证项；对应的跟踪 Issue 带 `ready-for-agent` 标签。
- **更新日志**：[CHANGELOG.md](CHANGELOG.md)。
- **版本选择**：v1.0.0 是首个公开预览，保留现有 APK 的 1.0.0（versionCode 1）版本号；先完成真机验证与正式签名，再进入稳定版发布。`1.x` 内保持本地曲谱与设置格式兼容，不兼容的模型变动再升主版本。
- **发布产物**：APK 与 `SHA256SUMS.txt` 仅作为 GitHub Release 附件，不进入 Git；本机构建产物放在被忽略的 `dist/` 目录。

## 能做什么

- **曲谱库**：内置两首原创练习小曲；自建、导入和识谱得到的曲谱统一保存在本机曲库，可切换、编辑或删除。
- **会走光线的谱面**：六线谱按小节排版，当前音符附近的光线循环掠过；点按谱面任意位置可以跳转。内置「匀速横扫」「斜向光束」「波浪起伏」三种轨迹，点顶部轨迹标签可进入**自定义光线轨迹**：点按空白处加节点，拖动节点改路线，最多 12 个节点，可撤销和恢复默认；保存后会跟随这首曲谱存储。
- **播放与速度**：播放／暂停／回到开头／进度拖动；BPM 可在 30–240 间调节，播放中调整速度保留当前位置。可调播放音量，以及光线声画偏移（听拍与看谱对齐）。
- **节拍器**：独立的节拍器页面，可设速度、每小节拍数、拍号单位、细分（1／2／3／4）与首拍重音；声音总音量可在声音页调节，播放器内也能单独打开「随谱节拍器」声音。
- **正确出声与练法指导**：按谱面把音高、起音时值、扫弦方向和技法编译成播放时间线；谱面会给出和弦图、扫弦箭头和简单弹法文字提示（可在设置开关）。支持五档音色：钢弦民谣、尼龙古典、清音电琴、暖木民谣、轻过载。
- **音准与自我纠错**：麦克风练习模式按谱面的时间窗口监听你弹的音，对单音给出 Perfect／Good／Miss 与音高偏差反馈；和弦、扫弦按命中比例判定，但当前麦克风检测以单音基频为主，建议逐音或分解和弦核对，复合音可能只被部分识别。也有调音器；房间噪声、泛音和同时拨多根弦都会影响结果，得分应作为参考，而不是替代耳朵。
- **写谱编辑器**：自建或校对本机曲谱；按小节添加、修改、复制、删除事件，包括单音、和弦、扫弦、拍弦／打板等技法名称、节奏时值，以及从和弦库填入指法、管理自定义和弦。保存后立即参与播放与练习。
- **导入与识谱**：导入 `.tab`／`.txt` 六线谱，或扫描 PDF／图片。扫描全程在本机完成，不上传云端、不需要 API key：Android `PdfRenderer` 光栅化页面，ML Kit 中文＋拉丁文字识别负责标题、速度和品位、技法字母，随后用自研网格识别把 OCR 符号放回六条弦与小节中。识别结果永远先进入**可编辑草稿**，不会未经确认直接写入曲库。

## 识谱能力的边界

这不是「什么谱都能一键变完美」的通用 OMR。当前本地网格识谱针对**清晰印刷体六线谱**，能辅助定位六条弦线、小节线和品位数字，以及少量 H／P／B／R／S 等技法字母；节奏按拍号估算为均分。它**不能完整还原创作曲的节奏型、拍弦符号含义、击勾弦／滑音／推弦／泛音细节、和弦图、简谱、歌词和手写标记**。你提供的扫描资料版式、装饰背景和专用技法图例尤其复杂，导入后需要对照原页在编辑器里补齐与校对。识谱报告会明确列出已识别与未还原的项目。

## 工程结构

```
lib/
  main.dart, app_controller.dart     启动门、全局播放状态、曲库与设置协调
  models/models.dart                 Score、小节、事件、光线路径、问题清单模型
  core/
    compiler.dart                    曲谱 → 播放时间线（反复、延音、扫弦、和弦）
    tab_parser.dart                  手写／OCR 的 ASCII 六线谱解析
    grid_omr.dart                    PDF 页面六线／小节线检测与 OCR 坐标回填
    ocr_service.dart                 PdfRenderer 通道、ML Kit 中文＋拉丁识谱、回退逻辑
    repository.dart                  本机 JSON 曲库、导入文件、损坏文件保留与原子写入
    audio_service.dart               到 Kotlin 音频引擎的通道
    practice_engine.dart, tuner.dart 麦克风练习判定与音高工具
    chords.dart, seed.dart, timbres.dart
  screens/                           首页、曲库、识谱、编辑器、练习、节拍器、声音、设置
  widgets/                           六线谱与光线绘制、和弦图、光路编辑、通用控件
  theme.dart                         深色工作台＋暖色纸面的视觉主题
android/app/src/main/kotlin/com/tabloom/app/
  MainActivity.kt                    注册原生插件
  AudioEngine.kt                     AudioTrack 合成器、节拍器、单独试听与播放事件
  TabloomPlugins.kt                  音频／文档通道桥接
test/
  core_test.dart                     时间线、解析、练习判定、光路采样
  grid_omr_test.dart                 合成六线谱页面上的 OCR 坐标绑定测试
specs/                               产品与工程规格（v1.0.0）
tool/                                仅本地的网格识谱命令行冒烟工具
.agents/skills/verify-tabloom/       项目级真机/模拟器验收技能与功能地图
scripts/tabloom-verify.ps1           隔离 API 30 模拟器启动、驱动、取证与清理助手
```

## 开发与验证

环境：Flutter 3.44.9（stable）、Dart 3.12.2、OpenJDK 17、Android SDK 36。

```powershell
flutter pub get
flutter test
flutter analyze
flutter build apk --release
```

本次交付前已验证：

- `flutter test`：12 项单元测试全部通过（含光线匀速采样、BPM 毫秒换算、六线谱解析、练习判定、合成图的 OCR 品位映射）。
- `flutter analyze`：No issues found。
- `flutter build apk --release`：构建成功，APK 由 Android SDK 的 `apksigner` 以 v2 方案验证通过。
- 网格识谱在当前工作环境中用 PDF 渲染的 13 页不同版式样例做过冒烟测试；尾行很短、装饰背景重或非标准排版的页面仍可能漏检，因此产品流程把它限定为需校对的草稿。
- **已在独立 API 30 x86_64 模拟器上验证**：`scripts/tabloom-verify.ps1` 安装 release APK 后，实际走通了光照路径切换与保存、循环播放跨过 24 秒时长边界、暂停以及 AudioTrack 状态切换。证据保存在本机被 Git 忽略的 `.verify/evidence/playback-light/`。项目级验收技能见 [verify-tabloom](.agents/skills/verify-tabloom/SKILL.md)，功能地图与已/未验证边界见 [features/README.md](.agents/skills/verify-tabloom/features/README.md)。
- **仍未在 Android 真机上运行过**：模拟器验证不能替代具体机型的麦克风、音频延迟、触感、SysBar 行为与识谱体验实测；首次安装建议先在安静环境试一首示例曲，再试导入和练习。

## 主要限制

- **音频**：吉他声音由本机合成，不是采样音源；原生层没有做低延迟优化或专业监听输出，不同机型的延迟与音量曲线可能不同。可用「光线偏移」微调声画关系。
- **麦克风**：练习得分取决于拾音、环境噪声、泛音和拨弦力度；和弦判定按到达音符比例给结果，不能可靠识别每一根弦。建议戴耳机、只用一路外放，必要时用调音器先校音。
- **识谱**：见上文边界。含和弦图、简谱、歌词、拍弦图例、泛音和滑音等组合技法的页面尤其需要人工校对。
- **数据**：曲库与设置保存在应用私有目录；卸载会清除。数据文件损坏时，仓储会保留坏文件并尝试从可读部分恢复。
- **发布签名**：当前使用 debug 证书签名，仅供本地安装与测试。

## 许可证

仓库目前没有声明开源许可证，相关许可与再分发条件由仓库所有者决定后再补充。
