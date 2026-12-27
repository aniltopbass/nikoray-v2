import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikoray/core/models/vpn_config.dart';
import 'package:nikoray/core/parsers/share_link.dart';
import 'package:nikoray/core/providers/config_list_provider.dart';
import 'package:nikoray/core/providers/group_provider.dart';
import 'package:nikoray/core/providers/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  ProviderContainer open() {
    final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    return c;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('only the default tab exists until a group is made', () {
    final c = open();
    expect(c.read(groupTabsProvider), [(kLocalGroup, 'Varsayılan')]);
    final g = c.read(groupProvider.notifier).add('Oyun');
    expect(c.read(groupTabsProvider).map((t) => t.$1), [kLocalGroup, g.id, kAllGroups]);
  });

  test('groups and renames survive a restart', () {
    final a = open();
    final g = a.read(groupProvider.notifier).add('Oyun');
    a.read(groupProvider.notifier).rename(g.id, 'İş');
    expect(open().read(groupProvider).single.name, 'İş');
  });

  test('deleting a group keeps its profiles in the default group', () {
    final c = open();
    final g = c.read(groupProvider.notifier).add('Oyun');
    final list = c.read(configListProvider.notifier);
    list.addAll([ShareLink.parse('anytls://p@a.example.com:443#A', group: g.id)!]);
    c.read(groupProvider.notifier).remove(g.id);
    expect(c.read(groupProvider), isEmpty);
    expect(c.read(configListProvider).single.group, kLocalGroup);
    expect(open().read(configListProvider).single.group, kLocalGroup);
  });
}
