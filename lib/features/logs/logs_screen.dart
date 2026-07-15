import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/theme/app_theme.dart';

class LogsScreen extends ConsumerStatefulWidget {
  const LogsScreen({super.key});

  @override
  ConsumerState<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends ConsumerState<LogsScreen> {
  final ScrollController _controller = ScrollController();
  String _filter = 'Tümü';
  int _lastCount = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<String> _filterLogs(List<String> logs) {
    if (_filter == 'Tümü') return logs;
    final term = _filter.toLowerCase();
    return logs.where((log) => log.toLowerCase().contains(term)).toList();
  }

  Color _colorFor(String log) {
    final lower = log.toLowerCase();
    if (lower.contains('error') || lower.contains('hata')) return AppColors.error;
    if (log.contains('Connected') || log.contains('Bağlan')) return AppColors.connected;
    return AppColors.textSecondary;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(connectionProvider);
    final logs = _filterLogs(state.logs).reversed.toList();
    if (state.logs.length != _lastCount) {
      _lastCount = state.logs.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_controller.hasClients) {
          _controller.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bağlantı Logları'),
        actions: [
          IconButton(
            onPressed: () {
              ref.read(connectionProvider.notifier).clearLogs();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Loglar temizlendi')));
            },
            icon: const Icon(Icons.delete_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: ['Tümü', 'SSH', 'SSL', 'Proxy', 'Hata', 'Ping'].map((filter) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(filter),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: logs.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.article_outlined, size: 54, color: AppColors.textHint),
                        SizedBox(height: 12),
                        Text('Henüz log yok', style: TextStyle(color: AppColors.textSecondary)),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _controller,
                    padding: const EdgeInsets.all(16),
                    itemCount: logs.length,
                    itemBuilder: (context, index) {
                      final log = logs[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          log,
                          style: TextStyle(
                            color: _colorFor(log),
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Share.share(state.logs.join('\n')),
        child: const Icon(Icons.share_rounded),
      ),
    );
  }
}
