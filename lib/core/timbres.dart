class TimbreProfile {
  const TimbreProfile({
    required this.id,
    required this.label,
    required this.caption,
    required this.previewMidis,
  });

  final String id;
  final String label;
  final String caption;
  final List<int> previewMidis;
}

const kTimbres = <TimbreProfile>[
  TimbreProfile(
    id: 'steel',
    label: '钢弦民谣',
    caption: '明亮、带拨片颗粒与共鸣箱尾音',
    previewMidis: [45, 52, 57, 61, 64],
  ),
  TimbreProfile(
    id: 'nylon',
    label: '尼龙古典',
    caption: '圆润温暖，适合指弹与分解和弦',
    previewMidis: [45, 52, 57, 61, 64],
  ),
  TimbreProfile(
    id: 'clean',
    label: '清音电琴',
    caption: '干净紧实，音符分离清楚',
    previewMidis: [52, 59, 64, 68],
  ),
  TimbreProfile(
    id: 'warm',
    label: '暖木民谣',
    caption: '暗一些的木质感，低频更饱满',
    previewMidis: [45, 52, 57, 61, 64],
  ),
  TimbreProfile(
    id: 'overdrive',
    label: '轻过载',
    caption: '轻微失真，给扫弦一点边缘感',
    previewMidis: [52, 59, 64, 68],
  ),
];

TimbreProfile timbreById(String id) =>
    kTimbres.firstWhere((e) => e.id == id, orElse: () => kTimbres.first);

const kLightPresetLabels = <String, String>{
  'sweep': '匀速横扫',
  'diagonal': '斜向光束',
  'wave': '波浪起伏',
  'custom': '我的轨迹',
};
