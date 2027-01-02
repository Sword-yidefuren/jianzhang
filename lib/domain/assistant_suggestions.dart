const String followUpMarker = '〔追问〕';

final RegExp _followUpSplitter = RegExp(r'[｜|/\n、]+');
final RegExp _leadingIndex = RegExp(r'^\s*\d+[\.\、\)]\s*');
final RegExp _edgeQuotes = RegExp(r'''^[「『“"'`]+|[」』”"'`]+$''');

/// 从 AI 回复末尾提取「〔追问〕问题1｜问题2｜问题3」。
({String body, List<String> followUps}) extractFollowUps(String text) {
  final idx = text.lastIndexOf(followUpMarker);
  if (idx == -1) {
    return (body: text, followUps: const <String>[]);
  }
  final body = text.substring(0, idx).trimRight();
  final rawTail = text.substring(idx + followUpMarker.length);
  final seen = <String>{};
  final result = <String>[];

  for (final part in rawTail.split(_followUpSplitter)) {
    var item = part.replaceFirst(_leadingIndex, '').trim();
    item = item.replaceAll(_edgeQuotes, '').trim();
    if (item.isEmpty || item.length > 20) continue;
    if (seen.add(item)) {
      result.add(item);
      if (result.length >= 3) break;
    }
  }

  return (body: body, followUps: List.unmodifiable(result));
}

/// 流式输出显示时，裁剪掉追问标记及其后内容（含末尾未完结的标记前缀）。
String stripFollowUpForDisplay(String partial) {
  final idx = partial.indexOf(followUpMarker);
  if (idx != -1) {
    return partial.substring(0, idx).trimRight();
  }
  for (var len = followUpMarker.length - 1; len >= 1; len--) {
    final prefix = followUpMarker.substring(0, len);
    if (partial.endsWith(prefix)) {
      return partial.substring(0, partial.length - len);
    }
  }
  return partial;
}

/// 根据日期动态生成空态快捷提问。
List<String> buildStarterPrompts(DateTime now) {
  final prompts = <String>[
    '本月消费复盘',
    '买 300 元东西超非刚需吗',
    '最近 7 天钱花哪了',
    '午饭28 咖啡18 帮我记一下',
  ];
  if (now.day <= 5) {
    prompts[0] = '上月消费复盘';
  } else if (now.day >= 25) {
    prompts[1] = '这个月能存多少';
  }
  return prompts;
}
