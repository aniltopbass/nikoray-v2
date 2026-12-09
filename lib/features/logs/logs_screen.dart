import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers/connection_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../shared/ui/components.dart';

class LogsScreen extends ConsumerStatefulWidget {
  const LogsScreen({super.key});
  @override
  ConsumerState<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends ConsumerState<LogsScreen> {
  final _scroll = ScrollController();
  bool _follow = true;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Color _color(LogLevel l) => switch (l) {
        LogLevel.ok => NkColors.success,
        LogLevel.warn => NkColors.warning,
        LogLevel.error => NkColors.danger,
        LogLevel.info => NkColors.text2,
      };

  String _text(List<LogEntry> logs) =>
      logs.map((e) => '[${Fmt.time(e.time)}] ${e.level.name.toUpperCase()} ${e.message}').join('\n');

  @override
  Widget build(BuildContext context) {
    final logs = ref.watch(connectionProvider.select((s) => s.logs));
    if (_follow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
    return NkScaffold(
      appBar: AppBar(
        title: const Text('Günlük'),
        actions: [
          IconButton(
            tooltip: _follow ? 'Otomatik kaydırma açık' : 'Otomatik kaydırma kapalı',
            onPressed: () => setState(() => _follow = !_follow),
            icon: Icon(Icons.vertical_align_bottom_rounded, color: _follow ? NkColors.accent : NkColors.text3),
          ),
          IconButton(
            tooltip: 'Kopyala',
            onPressed: logs.isEmpty ? null : () => nkCopy(context, _text(logs), label: 'Günlük'),
            icon: const Icon(Icons.copy_rounded),
          ),
          IconButton(
            tooltip: 'Paylaş',
            onPressed: logs.isEmpty ? null : () => Share.share(_text(logs), subject: 'NikoRay günlüğü'),
            icon: const Icon(Icons.ios_share_rounded),
          ),
          IconButton(
            tooltip: 'Temizle',
            onPressed: logs.isEmpty ? null : () => ref.read(connectionProvider.notifier).clearLogs(),
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: logs.isEmpty
          ? const NkEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Günlük boş',
              message: 'Bağlantı adımları ve hatalar burada görünür.',
            )
          : ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(NkSpace.lg, NkSpace.sm, NkSpace.lg, NkSpace.xxl),
              itemCount: logs.length,
              itemBuilder: (_, i) {
                final e = logs[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(Fmt.time(e.time), style: NkText.mono.copyWith(color: NkColors.text3)),
                    const SizedBox(width: NkSpace.md),
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(top: 7, right: NkSpace.sm),
                      decoration: BoxDecoration(color: _color(e.level), shape: BoxShape.circle),
                    ),
                    Expanded(
                      child: SelectableText(e.message,
                          style: NkText.mono.copyWith(
                              color: e.level == LogLevel.info ? NkColors.text : _color(e.level))),
                    ),
                  ]),
                );
              },
            ),
    );
  }
}
