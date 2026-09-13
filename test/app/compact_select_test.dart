import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/languages.dart';
import 'package:translate_lite/ui/app_widgets.dart';

void main() {
  testWidgets('CompactSelect 按钮高度只有 34', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CompactSelect<String>(
            value: 'zh-CN',
            items: <String>['zh-CN', 'en'],
            labelOf: languageLabel,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(CompactSelect<String>)).height, 34);
    expect(find.text('简体中文'), findsOneWidget);
  });

  testWidgets('点开后菜单项高度小于系统默认的 48', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CompactSelect<String>(
            value: 'zh-CN',
            items: <String>['zh-CN', 'en'],
            labelOf: languageLabel,
            onSelected: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();

    final englishItem = find.widgetWithText(MenuItemButton, '英语');
    expect(englishItem, findsOneWidget);
    expect(tester.getSize(englishItem).height, lessThan(48));
  });

  testWidgets('菜单宽度跟随控件，且整行都能点', (tester) async {
    const width = 220.0;
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: CompactSelect<String>(
                value: 'zh-CN',
                items: <String>['zh-CN', 'en'],
                labelOf: languageLabel,
                onSelected: (value) => selected = value,
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();

    // 菜单面板宽度必须等于控件宽度
    final panel = find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_MenuPanel',
    );
    final panelRect = tester.getRect(panel);
    expect(panelRect.width, width);

    // 点第一行最右侧（远离文字的地方）也应该命中
    await tester.tapAt(Offset(panelRect.right - 16, panelRect.top + 16));
    await tester.pumpAndSettle();
    expect(selected, 'zh-CN');
  });
}
