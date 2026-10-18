import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// 页面统一视觉：浅灰圆角块，不用描边框，靠底色分层。

Color boxColor(ColorScheme scheme) =>
    scheme.surfaceContainerHighest.withValues(alpha: 0.6);

BoxDecoration boxDecoration(ColorScheme scheme, {double radius = 12}) =>
    BoxDecoration(
      color: boxColor(scheme),
      borderRadius: BorderRadius.circular(radius),
    );

/// 占位提示文字：比正文浅一档，避免和真实输入混淆。
TextStyle hintTextStyle(ColorScheme scheme, {double fontSize = 14}) =>
    TextStyle(
      color: scheme.onSurfaceVariant.withValues(alpha: 0.45),
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
    );

/// 无边框的裸输入框（翻译页那两个浅灰块里用）。
InputDecoration borderlessInput(ColorScheme scheme, {String? hint}) =>
    InputDecoration(
      border: InputBorder.none,
      hintText: hint,
      hintStyle: hintTextStyle(scheme),
    );

/// 无边框填充输入框。标签不放框里，改由 [LabeledField] 单独一行，避免和输入内容挤在一起。
InputDecoration filledInput(
  ColorScheme scheme, {
  String? label,
  String? hint,
  Widget? suffixIcon,
  bool dense = true,
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    hintStyle: hintTextStyle(scheme),
    suffixIcon: suffixIcon,
    isDense: dense,
    filled: true,
    fillColor: boxColor(scheme),
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(color: scheme.primary, width: 1.2),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  );
}

/// 浅灰圆角容器：输入区与译文区共用。
class FilledBox extends StatelessWidget {
  const FilledBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: boxDecoration(Theme.of(context).colorScheme),
      child: child,
    );
  }
}

class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      icon: Icon(icon),
      onPressed: onTap,
    );
  }
}

/// 设置分组：标题 + 一组字段，整块浅灰圆角。
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.children,
    this.trailing,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: boxDecoration(theme.colorScheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

/// 页面顶栏：可拖拽移动窗口。
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    this.leading,
    this.title,
    this.actions = const <Widget>[],
  });

  final Widget? leading;
  final String? title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DragToMoveArea(
      child: Row(
        children: <Widget>[
          ?leading,
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                title!,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const Spacer(),
          ...actions,
        ],
      ),
    );
  }
}

/// 标签在上、控件在下（两行），需要时右侧可挂小按钮。
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.trailing,
    this.bottomGap = 12,
  });

  final String label;
  final Widget child;
  final Widget? trailing;
  final double bottomGap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

/// 小号文字按钮（保存之类）。
ButtonStyle smallTextButton() => TextButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 10),
  minimumSize: const Size(0, 30),
  textStyle: const TextStyle(fontSize: 13),
);

/// 小号描边按钮（修改、如何解决之类）。
ButtonStyle smallOutlinedButton() => OutlinedButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 14),
  minimumSize: const Size(0, 30),
  textStyle: const TextStyle(fontSize: 12),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
);

/// 紧凑下拉：替代行高被锁死在 48 的 DropdownButton / PopupMenuItem。
class CompactSelect<T> extends StatelessWidget {
  const CompactSelect({
    super.key,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onSelected,
    this.itemBuilder,
    this.leading,
    this.textAlign = TextAlign.left,
    this.height = 34,
    this.itemHeight = 34,
  });

  final T value;
  final List<T> items;
  final String Function(T item) labelOf;
  final ValueChanged<T> onSelected;
  final Widget Function(T item)? itemBuilder;
  final Widget? leading;
  final TextAlign textAlign;
  final double height;
  final double itemHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    final align = textAlign == TextAlign.right
        ? Alignment.centerRight
        : Alignment.centerLeft;

    // 菜单宽度对齐触发控件：用 LayoutBuilder 拿到本控件宽度，再钉给菜单。
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final hasWidth = width.isFinite && width > 0;
        return MenuAnchor(
          style: MenuStyle(
            padding: WidgetStateProperty.all(
              const EdgeInsets.symmetric(vertical: 4),
            ),
            shape: WidgetStateProperty.all(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            minimumSize: hasWidth
                ? WidgetStateProperty.all(Size(width, 0))
                : null,
            maximumSize: hasWidth
                ? WidgetStateProperty.all(Size(width, double.infinity))
                : null,
          ),
          menuChildren: <Widget>[
            for (final item in items)
              MenuItemButton(
                onPressed: () => onSelected(item),
                style: MenuItemButton.styleFrom(
                  // 最小宽度钉成控件宽度，整行才都能点
                  minimumSize: Size(hasWidth ? width : 0, itemHeight),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  textStyle: labelStyle,
                ),
                child:
                    itemBuilder?.call(item) ??
                    Align(
                      alignment: align,
                      child: Text(labelOf(item), style: labelStyle),
                    ),
              ),
          ],
          builder: (context, controller, _) => InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () =>
                controller.isOpen ? controller.close() : controller.open(),
            child: Container(
              height: height,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              child: Row(
                children: <Widget>[
                  ?leading,
                  if (leading != null) const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: align,
                      child: Text(
                        labelOf(value),
                        style: labelStyle,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down, size: 16),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
