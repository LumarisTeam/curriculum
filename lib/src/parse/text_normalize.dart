/// 周次与节次字段共用的字符级归一化。
///
/// 教务系统的课表文本里混着全角数字、六种破折号、中文顿号，兼容性全靠这一层。
/// 归一化失败的正则是一条通往无穷 bug 的路，所以这一层被独立出来并单独测试。
library;

/// 全角数字 `０-９` 到半角 `0-9` 的映射。
const Map<String, String> _fullWidthDigits = <String, String>{
  '０': '0',
  '１': '1',
  '２': '2',
  '３': '3',
  '４': '4',
  '５': '5',
  '６': '6',
  '７': '7',
  '８': '8',
  '９': '9',
};

/// 各种"列表分隔"字符到半角逗号的映射。
const Map<String, String> _listSeparators = <String, String>{
  '，': ',',
  '、': ',',
  '；': ',',
  ';': ',',
  '·': ',',
  '・': ',',
};

/// 各种"区间分隔"字符到半角连字符的映射。
///
/// 含 `至` / `到` —— 中文里 `1至16周`、`1到16周` 都是合法写法。
const Map<String, String> _rangeSeparators = <String, String>{
  '～': '-',
  '~': '-',
  '－': '-',
  '—': '-',
  '–': '-',
  '−': '-',
  'ー': '-',
  '至': '-',
  '到': '-',
};

/// 各种括号到半角括号的映射。
const Map<String, String> _brackets = <String, String>{
  '（': '(',
  '）': ')',
  '［': '[',
  '］': ']',
  '【': '[',
  '】': ']',
  '｛': '{',
  '｝': '}',
};

/// 以 UTF-16 码元为键的替换表。所有键都在 BMP 内，按码元处理与按码点等价。
final Map<int, int> _digitUnits = _unitTable(<Map<String, String>>[_fullWidthDigits]);
final Map<int, int> _separatorUnits = _unitTable(<Map<String, String>>[
  _listSeparators,
  _rangeSeparators,
  _brackets,
]);
final Map<int, int> _parsingUnits = <int, int>{..._digitUnits, ..._separatorUnits};

Map<int, int> _unitTable(List<Map<String, String>> tables) => <int, int>{
  for (final table in tables)
    for (final entry in table.entries) entry.key.codeUnitAt(0): entry.value.codeUnitAt(0),
};

/// 需要被当作普通空格处理的宽空白。
///
/// 含 `&nbsp;` 解码后的 U+00A0、全角空格 U+3000、若干 en/em 空格与 BOM。
bool _isWideWhitespace(int unit) =>
    unit >= 0xA0 &&
    (unit == 0xA0 ||
        unit == 0x3000 ||
        (unit >= 0x2000 && unit <= 0x200A) ||
        unit == 0x202F ||
        unit == 0x205F ||
        unit == 0x1680 ||
        unit == 0xFEFF);

/// 与正则 `\s` 覆盖同一组字符。
bool _isWhitespace(int unit) =>
    unit == 0x20 ||
    (unit >= 0x09 && unit <= 0x0D) ||
    unit == 0x2028 ||
    unit == 0x2029 ||
    _isWideWhitespace(unit);

String _mapUnits(String input, Map<int, int> table) {
  List<int>? out;
  for (var i = 0; i < input.length; i++) {
    final replacement = table[input.codeUnitAt(i)];
    if (replacement == null) continue;
    // 绝大多数文本不需要改动，首次命中才复制。
    (out ??= input.codeUnits.toList())[i] = replacement;
  }
  return out == null ? input : String.fromCharCodes(out);
}

/// 把全角数字替换为半角。
String normalizeDigits(String input) => _mapUnits(input, _digitUnits);

/// 把各种列表与区间分隔符、括号统一为半角写法。
String normalizeSeparators(String input) => _mapUnits(input, _separatorUnits);

/// 把宽空白字符替换为普通空格。
String normalizeWhitespace(String input) {
  List<int>? out;
  for (var i = 0; i < input.length; i++) {
    if (!_isWideWhitespace(input.codeUnitAt(i))) continue;
    (out ??= input.codeUnits.toList())[i] = 0x20;
  }
  return out == null ? input : String.fromCharCodes(out);
}

/// 一步到位：数字、分隔符、括号全部归一化，并**删除所有空白**。
///
/// 删除空白是刻意的：`1-8周 单` 与 `1-8周单` 应当等价。
String normalizeForParsing(String input) {
  final out = <int>[];
  var changed = false;
  for (var i = 0; i < input.length; i++) {
    final unit = input.codeUnitAt(i);
    if (_isWhitespace(unit)) {
      changed = true;
      continue;
    }
    final replacement = _parsingUnits[unit];
    if (replacement != null) changed = true;
    out.add(replacement ?? unit);
  }
  return changed ? String.fromCharCodes(out) : input;
}
