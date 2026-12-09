import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Feedback helpers
// ─────────────────────────────────────────────────────────────────────────────

void nkToast(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            size: 18, color: error ? NkColors.danger : NkColors.success),
        const SizedBox(width: NkSpace.md),
        Expanded(child: Text(message)),
      ]),
      duration: const Duration(milliseconds: 2200),
    ));
}

Future<void> nkCopy(BuildContext context, String text, {String? label}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) nkToast(context, '${label ?? 'Metin'} kopyalandı');
}

Future<bool> nkConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirm = 'Onayla',
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          style: TextButton.styleFrom(foregroundColor: NkColors.text2),
          child: const Text('Vazgeç'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(
              foregroundColor: destructive ? NkColors.danger : NkColors.accent),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<String?> nkPrompt(
  BuildContext context, {
  required String title,
  String? initial,
  String? hint,
  String? helper,
  TextInputType keyboard = TextInputType.text,
  String action = 'Kaydet',
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: keyboard,
        style: NkText.body,
        decoration: InputDecoration(hintText: hint, helperText: helper),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          style: TextButton.styleFrom(foregroundColor: NkColors.text2),
          child: const Text('Vazgeç'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: Text(action),
        ),
      ],
    ),
  );
}

Future<T?> nkSheet<T>(BuildContext context,
    {required Widget Function(BuildContext) builder, bool scroll = false}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: scroll,
    useSafeArea: true,
    builder: builder,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Buttons
// ─────────────────────────────────────────────────────────────────────────────

enum NkPillStyle { primary, danger, neutral }

/// Full-width pill button — the primary action of a screen.
class NkPillButton extends StatelessWidget {
  const NkPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = NkPillStyle.primary,
    this.busy = false,
    this.height = 56,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final NkPillStyle style;
  final bool busy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (style) {
      NkPillStyle.primary => (NkColors.accent, NkColors.onAccent, NkColors.accent),
      NkPillStyle.danger => (NkColors.surface2, NkColors.danger, NkColors.danger.withValues(alpha: .45)),
      NkPillStyle.neutral => (NkColors.surface2, NkColors.text, NkColors.border),
    };
    final enabled = onPressed != null;
    return AnimatedContainer(
      duration: NkMotion.normal,
      curve: NkMotion.curve,
      height: height,
      decoration: ShapeDecoration(
        color: enabled ? bg : NkColors.surface3,
        shape: StadiumBorder(side: BorderSide(color: enabled ? border : NkColors.border)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: busy ? null : onPressed,
          child: Center(
            child: AnimatedSwitcher(
              duration: NkMotion.fast,
              child: Row(
                key: ValueKey('$label$busy'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (busy)
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
                    )
                  else if (icon != null)
                    Icon(icon, size: 20, color: enabled ? fg : NkColors.text3),
                  if (busy || icon != null) const SizedBox(width: NkSpace.sm + 2),
                  Text(label,
                      style: NkText.button.copyWith(color: enabled ? fg : NkColors.text3)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Grouped lists (settings / tools style)
// ─────────────────────────────────────────────────────────────────────────────

class NkSection extends StatelessWidget {
  const NkSection({super.key, this.title, required this.children, this.footer, this.trailing});

  final String? title;
  final Widget? trailing;
  final List<Widget> children;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (i != children.length - 1) {
        items.add(const Divider(indent: 56));
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.md, NkSpace.lg, NkSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(NkSpace.xs, NkSpace.sm, NkSpace.xs, NkSpace.sm),
              child: Row(children: [
                Expanded(child: Text(title!.toUpperCase(), style: NkText.overline)),
                if (trailing != null) trailing!,
              ]),
            ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(children: items),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(NkSpace.xs, NkSpace.sm, NkSpace.xs, 0),
              child: Text(footer!, style: NkText.caption.copyWith(color: NkColors.text3)),
            ),
        ],
      ),
    );
  }
}

/// Rounded square icon used as the leading element of list rows.
class NkIconBox extends StatelessWidget {
  const NkIconBox(this.icon, {super.key, this.color = NkColors.text2, this.size = 36});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(NkRadius.sm + 2),
      ),
      child: Icon(icon, size: size * .55, color: color),
    );
  }
}

class NkTile extends StatelessWidget {
  const NkTile({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor = NkColors.text2,
    this.trailing,
    this.onTap,
    this.chevron = true,
    this.danger = false,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color iconColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final bool danger;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final titleColor = !enabled
        ? NkColors.text3
        : danger
            ? NkColors.danger
            : NkColors.text;
    return InkWell(
      onTap: enabled ? onTap : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: NkSpace.md + 2, vertical: NkSpace.md),
          child: Row(
            children: [
              if (icon != null) ...[
                NkIconBox(icon!, color: danger ? NkColors.danger : (enabled ? iconColor : NkColors.text3), size: 32),
                const SizedBox(width: NkSpace.md + 2),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: NkText.body.copyWith(color: titleColor)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: NkText.caption, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: NkSpace.sm), trailing!],
              if (trailing == null && chevron && onTap != null && enabled)
                const Icon(Icons.chevron_right_rounded, color: NkColors.text3, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

class NkSwitchTile extends StatelessWidget {
  const NkSwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.icon,
    this.iconColor = NkColors.text2,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return NkTile(
      title: title,
      subtitle: subtitle,
      icon: icon,
      iconColor: iconColor,
      onTap: () => onChanged(!value),
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }
}

/// Value row: label on the left, current value on the right.
class NkValueTile extends StatelessWidget {
  const NkValueTile({super.key, required this.title, required this.value, this.icon, this.onTap, this.subtitle});
  final String title;
  final String value;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return NkTile(
      title: title,
      subtitle: subtitle,
      icon: icon,
      onTap: onTap,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: Text(value,
              style: NkText.label, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right),
        ),
        if (onTap != null) ...[
          const SizedBox(width: 2),
          const Icon(Icons.chevron_right_rounded, color: NkColors.text3, size: 22),
        ],
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Badges, chips, states
// ─────────────────────────────────────────────────────────────────────────────

class NkBadge extends StatelessWidget {
  const NkBadge(this.text, {super.key, this.color = NkColors.text2, this.filled = false});
  final String text;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: .5,
          color: filled ? NkColors.onAccent : color,
          height: 1.2,
        ),
      ),
    );
  }
}

class NkEmptyState extends StatelessWidget {
  const NkEmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(NkSpace.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NkIconBox(icon, size: 56, color: NkColors.text3),
            const SizedBox(height: NkSpace.lg),
            Text(title, style: NkText.heading, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: NkSpace.sm),
              Text(message!, style: NkText.label, textAlign: TextAlign.center),
            ],
            if (action != null) ...[const SizedBox(height: NkSpace.xl), action!],
          ],
        ),
      ),
    );
  }
}

/// Labelled text field with consistent spacing for forms.
class NkField extends StatelessWidget {
  const NkField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.helper,
    this.keyboard,
    this.obscure = false,
    this.maxLines = 1,
    this.mono = false,
    this.suffix,
    this.validator,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? helper;
  final TextInputType? keyboard;
  final bool obscure;
  final int maxLines;
  final bool mono;
  final Widget? suffix;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: NkSpace.md),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboard,
        obscureText: obscure,
        maxLines: obscure ? 1 : maxLines,
        minLines: 1,
        validator: validator,
        onChanged: onChanged,
        style: mono ? NkText.mono.copyWith(color: NkColors.text, fontSize: 14) : NkText.body,
        decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, suffixIcon: suffix),
      ),
    );
  }
}

/// Small segmented selector used inside forms and settings.
class NkSegmented<T> extends StatelessWidget {
  const NkSegmented({super.key, required this.value, required this.items, required this.onChanged});
  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: NkColors.surface2,
        borderRadius: BorderRadius.circular(NkRadius.pill),
        border: Border.all(color: NkColors.border),
      ),
      child: Row(
        children: items.entries.map((e) {
          final sel = e.key == value;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(e.key),
              child: AnimatedContainer(
                duration: NkMotion.fast,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: sel ? NkColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(NkRadius.pill),
                ),
                child: Text(
                  e.value,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                    color: sel ? NkColors.onAccent : NkColors.text2,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Section label used above form groups.
class NkFormLabel extends StatelessWidget {
  const NkFormLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(NkSpace.xs, NkSpace.lg, NkSpace.xs, NkSpace.sm),
        child: Text(text.toUpperCase(), style: NkText.overline),
      );
}

/// Output console used by diagnostic tools.
class NkConsole extends StatelessWidget {
  const NkConsole({super.key, required this.lines, this.emptyText = 'Sonuç yok', this.controller});
  final List<NkLine> lines;
  final String emptyText;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: NkColors.surface,
        borderRadius: BorderRadius.circular(NkRadius.md),
        border: Border.all(color: NkColors.border),
      ),
      child: lines.isEmpty
          ? Center(child: Text(emptyText, style: NkText.label.copyWith(color: NkColors.text3)))
          : ListView.builder(
              controller: controller,
              padding: const EdgeInsets.all(NkSpace.md),
              itemCount: lines.length,
              itemBuilder: (_, i) => SelectableText(
                lines[i].text,
                style: NkText.mono.copyWith(color: lines[i].color),
              ),
            ),
    );
  }
}

class NkLine {
  const NkLine(this.text, [this.color = NkColors.text2]);
  final String text;
  final Color color;
}

/// Dropdown-like field that opens a bottom sheet of options.
class NkSelect extends StatelessWidget {
  const NkSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.labels = const {},
  });

  final String label;
  final String value;
  final List<String> options;
  final Map<String, String> labels;
  final ValueChanged<String> onChanged;

  String _name(String v) => labels[v] ?? (v.isEmpty ? 'Yok' : v);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: NkSpace.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(NkRadius.md),
        onTap: () async {
          final picked = await nkSheet<String>(context, scroll: true, builder: (ctx) {
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .7),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(NkSpace.xl, 0, NkSpace.xl, NkSpace.sm),
                      child: Text(label, style: NkText.title),
                    ),
                    for (final o in options)
                      ListTile(
                        title: Text(_name(o)),
                        trailing: o == value ? const Icon(Icons.check_rounded, color: NkColors.accent) : null,
                        onTap: () => Navigator.pop(ctx, o),
                      ),
                    const SizedBox(height: NkSpace.md),
                  ],
                ),
              ),
            );
          });
          if (picked != null) onChanged(picked);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: const Icon(Icons.expand_more_rounded, color: NkColors.text3),
          ),
          child: Text(_name(value), style: NkText.body),
        ),
      ),
    );
  }
}
