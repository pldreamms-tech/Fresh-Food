import 'dart:math' as math;

/// One line of on-device OCR, with the height of its box in pixels.
class OcrLine {
  const OcrLine(this.text, {this.boxHeight = 1});

  final String text;
  final double boxHeight;
}

/// Pull a grocery name out of packaging text.
///
/// Returns null when the picture does not contain a usable name, so the
/// screen can show 「识别失败，请手动输入」.
String? extractProductName(List<OcrLine> lines) {
  if (lines.isEmpty) return null;

  final scored = <_Scored>[];
  for (final line in lines) {
    final raw = line.text.trim();
    if (raw.isEmpty) continue;
    final han = hanOf(raw);
    final noise = _isNoise(raw);
    final word = _longestFoodWord(han.isEmpty ? raw : han);
    if (word != null) {
      final name = (!noise && han.length >= 2 && han.length <= 12 && han.contains(word))
          ? han
          : word;
      if (_generic.contains(name)) continue;
      scored.add(_Scored(name, _dictionaryScore(line, word, noise)));
      continue;
    }
    if (noise || han.length < 2 || han.length > 10) continue;
    if (_generic.contains(han)) continue;
    final compact = raw.replaceAll(RegExp(r'\s'), '');
    if (compact.isEmpty || han.length / compact.length < 0.6) continue;
    scored.add(_Scored(han, _prominenceScore(line, han)));
  }

  if (scored.isNotEmpty) {
    scored.sort((a, b) => b.score.compareTo(a.score));
    final best = scored.first;
    final dictionaryHit = _longestFoodWord(best.name) != null;
    if (dictionaryHit || best.score >= 20) return best.name;
  }
  return _englishFallback(lines);
}

class _Scored {
  const _Scored(this.name, this.score);

  final String name;
  final double score;
}

String hanOf(String text) => text.replaceAll(RegExp(r'[^\u4e00-\u9fff]'), '');

const _generic = <String>{
  '营养',
  '健康',
  '美味',
  '官方',
  '正品',
  '旗舰',
  '新品',
  '特价',
  '促销',
  '包邮',
  '日期',
  '规格',
  '含量',
  '食品',
  '饮料',
  '包装',
  '生产',
  '企业',
  '有限',
  '公司',
};

final _noisePattern = RegExp(
  r'(净含量|保质期|生产日期|配料|营养成分|贮存|储藏|存储条件|产品标准|生产许可|执行标准|厂名|厂址|产地|制造商|服务电话|客服|网址|条形码|食用方法|过敏原|温馨提示|扫一扫|二维码|http|www\.)',
  caseSensitive: false,
);

bool _isNoise(String raw) {
  final text = raw.trim();
  if (_noisePattern.hasMatch(text)) return true;
  if (RegExp(r'SC\d{5,}|GB/?T|QS\d').hasMatch(text)) return true;
  final han = hanOf(text);
  if (han.isEmpty) return true;
  if (RegExp(r'^\d').hasMatch(text) && han.length <= 2) return true;
  return false;
}

double _dictionaryScore(OcrLine line, String word, bool noise) {
  final height = math.min(line.boxHeight <= 0 ? 1.0 : line.boxHeight, 80.0);
  var score = word.length * 12 + height + 120;
  final han = hanOf(line.text);
  if (!noise && han.length <= 12) score += 40;
  if (noise) score *= 0.25;
  return score;
}

double _prominenceScore(OcrLine line, String han) {
  final lenScore = switch (han.length) {
    2 => 0.75,
    3 => 1.0,
    4 => 1.0,
    5 => 0.95,
    6 => 0.85,
    7 => 0.7,
    8 => 0.55,
    _ => 0.4,
  };
  final height = math.min(line.boxHeight <= 0 ? 1.0 : line.boxHeight, 80.0);
  return height * lenScore;
}

String? _longestFoodWord(String text) {
  if (text.isEmpty) return null;
  for (final word in _foodWordsLongestFirst) {
    if (text.contains(word)) return word;
  }
  return null;
}

String? _englishFallback(List<OcrLine> lines) {
  final blob = lines.map((line) => line.text).join(' ').toLowerCase();
  for (final entry in _englishLongestFirst) {
    final pattern = RegExp('\\b${RegExp.escape(entry.key)}\\b');
    if (pattern.hasMatch(blob)) return entry.value;
  }
  return null;
}

const _english = <String, String>{
  'whole wheat bread': '全麦面包',
  'pure milk': '纯牛奶',
  'whole milk': '全脂牛奶',
  'skim milk': '脱脂牛奶',
  'fresh milk': '鲜牛奶',
  'soy sauce': '酱油',
  'yogurt': '酸奶',
  'yoghurt': '酸奶',
  'bread': '面包',
  'eggs': '鸡蛋',
  'egg': '鸡蛋',
  'apple': '苹果',
  'banana': '香蕉',
  'milk': '牛奶',
};

final _englishLongestFirst = _english.entries.toList()
  ..sort((a, b) => b.key.length.compareTo(a.key.length));

const _foodWords = <String>[
  '原味酸奶',
  '希腊酸奶',
  '风味酸奶',
  '酸牛奶',
  '纯牛奶',
  '脱脂牛奶',
  '全脂牛奶',
  '鲜牛奶',
  '乳酸菌',
  '淡奶油',
  '炼乳',
  '奶粉',
  '羊奶',
  '酸奶',
  '牛奶',
  '奶酪',
  '黄油',
  '奶油',
  '土鸡蛋',
  '鹌鹑蛋',
  '咸鸭蛋',
  '鸡蛋',
  '鸭蛋',
  '皮蛋',
  '卤蛋',
  '全麦面包',
  '豆沙包',
  '肉包',
  '面包',
  '吐司',
  '馒头',
  '花卷',
  '包子',
  '烧饼',
  '油条',
  '蛋糕',
  '冷冻水饺',
  '意大利面',
  '方便面',
  '燕麦片',
  '大米',
  '小米',
  '糯米',
  '面粉',
  '挂面',
  '燕麦',
  '麦片',
  '年糕',
  '汤圆',
  '饺子',
  '水饺',
  '馄饨',
  '生抽酱油',
  '味极鲜',
  '番茄酱',
  '沙拉酱',
  '芝麻酱',
  '花生酱',
  '豆瓣酱',
  '辣椒酱',
  '甜面酱',
  '黄豆酱',
  '葵花籽油',
  '花生油',
  '菜籽油',
  '橄榄油',
  '玉米油',
  '大豆油',
  '芝麻油',
  '食用油',
  '调和油',
  '生抽',
  '老抽',
  '酱油',
  '蚝油',
  '腐乳',
  '豆豉',
  '料酒',
  '黄酒',
  '陈醋',
  '香醋',
  '米醋',
  '白醋',
  '食醋',
  '香油',
  '鸡胸肉',
  '五花肉',
  '火腿肠',
  '午餐肉',
  '鸡腿',
  '鸡翅',
  '鸡肉',
  '猪肉',
  '牛肉',
  '羊肉',
  '排骨',
  '培根',
  '香肠',
  '火腿',
  '腊肉',
  '腊肠',
  '肉松',
  '三文鱼',
  '基围虾',
  '带鱼',
  '黄鱼',
  '鲈鱼',
  '鳕鱼',
  '虾仁',
  '螃蟹',
  '鱿鱼',
  '墨鱼',
  '哈密瓜',
  '猕猴桃',
  '西红柿',
  '西兰花',
  '金针菇',
  '胡萝卜',
  '苹果',
  '香蕉',
  '橙子',
  '橘子',
  '葡萄',
  '草莓',
  '蓝莓',
  '芒果',
  '西瓜',
  '柠檬',
  '柚子',
  '桃子',
  '樱桃',
  '荔枝',
  '龙眼',
  '番茄',
  '土豆',
  '洋葱',
  '白菜',
  '青菜',
  '菠菜',
  '芹菜',
  '黄瓜',
  '茄子',
  '辣椒',
  '青椒',
  '豆角',
  '花菜',
  '生菜',
  '韭菜',
  '生姜',
  '大蒜',
  '大葱',
  '香菇',
  '木耳',
  '豆腐',
  '豆干',
  '豆浆',
  '腐竹',
  '豆腐干',
  '饼干',
  '薯片',
  '巧克力',
  '糖果',
  '冰淇淋',
  '雪糕',
  '月饼',
  '粽子',
  '绿豆糕',
  '瓜子',
  '花生',
  '核桃',
  '红枣',
  '枸杞',
  '蜂蜜',
  '果酱',
  '苹果汁',
  '橙汁',
  '果汁',
  '可乐',
  '雪碧',
  '啤酒',
  '葡萄酒',
  '红酒',
  '乌龙茶',
  '绿茶',
  '红茶',
  '茶叶',
  '咖啡',
  '矿泉水',
  '纯净水',
  '味精',
  '鸡精',
  '白糖',
  '冰糖',
  '食盐',
  '淀粉',
  '酵母',
  '榨菜',
  '泡菜',
  '酸菜',
  '酱菜',
  '海带',
  '紫菜',
  '粉丝',
  '粉条',
];

final _foodWordsLongestFirst = [..._foodWords]..sort((a, b) => b.length.compareTo(a.length));
