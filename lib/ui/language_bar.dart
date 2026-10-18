import 'package:flutter/material.dart';

import '../translate/languages.dart';
import 'app_widgets.dart';

/// 语言切换条：［源语言 ▾］［⇄］［目标语言 ▾］
class LanguageBar extends StatelessWidget {
  const LanguageBar({
    super.key,
    required this.source,
    required this.target,
    required this.onSourceChanged,
    required this.onTargetChanged,
    required this.onSwap,
  });

  final String source;
  final String target;
  final ValueChanged<String> onSourceChanged;
  final ValueChanged<String> onTargetChanged;
  final VoidCallback onSwap;

  static String _sourceLabel(String code) =>
      code == 'auto' ? kAutoDetect.label : languageLabel(code);

  static String _targetLabel(String code) =>
      code == 'auto' ? kAutoTarget.label : languageLabel(code);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 34,
      decoration: boxDecoration(scheme),
      child: Row(
        children: <Widget>[
          Expanded(
            child: CompactSelect<String>(
              value: source,
              items: <String>[
                kAutoDetect.code,
                ...kLanguages.map((l) => l.code),
              ],
              labelOf: _sourceLabel,
              onSelected: onSourceChanged,
            ),
          ),
          IconButton(
            tooltip: '交换语言',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            iconSize: 15,
            icon: const Icon(Icons.swap_horiz),
            onPressed: onSwap,
          ),
          Expanded(
            child: CompactSelect<String>(
              value: target,
              items: <String>[
                kAutoTarget.code,
                ...kLanguages.map((l) => l.code),
              ],
              labelOf: _targetLabel,
              onSelected: onTargetChanged,
            ),
          ),
        ],
      ),
    );
  }
}
