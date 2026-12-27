import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikoray/core/models/protocols.dart';
import 'package:nikoray/core/providers/config_list_provider.dart';
import 'package:nikoray/core/providers/prefs.dart';
import 'package:nikoray/core/router/app_router.dart';
import 'package:nikoray/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _pumpApp(WidgetTester tester) async {
  // Phone-sized surface (390 x 844 logical).
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const NikorayApp()));
  await tester.pumpAndSettle();
  return container;
}

/// Runs [body] as a desktop platform, where no native VPN channel is used.
void _testApp(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await body(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

void main() {
  _testApp('app starts on the profile list and the drawer opens the other screens', (tester) async {
    await _pumpApp(tester);
    expect(find.text('Henüz profil yok'), findsOneWidget);
    expect(find.text('Bağlı değil'), findsOneWidget);

    for (final (item, marker) in const [
      ('Araçlar', 'Host denetleyici'),
      ('Ayarlar', 'Otomatik yeniden bağlan'),
      ('Gruplar', 'Varsayılan'),
    ]) {
      tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(Drawer), matching: find.text(item)));
      await tester.pumpAndSettle();
      expect(find.text(marker), findsWidgets, reason: item);
      appRouter.pop();
      await tester.pumpAndSettle();
    }
  });

  _testApp('every ready protocol has an editor that opens, validates and lays out', (tester) async {
    await _pumpApp(tester);
    for (final p in ProtocolInfo.all.where((p) => p.ready)) {
      appRouter.push('/profile/new?protocol=${p.id}');
      await tester.pumpAndSettle();
      expect(find.text('Profili ekle'), findsOneWidget, reason: p.id);
      await tester.tap(find.text('Profili ekle'));
      await tester.pumpAndSettle();
      // Nothing is filled in, so the form must refuse to save.
      expect(find.text('Profili ekle'), findsOneWidget, reason: p.id);
      appRouter.pop();
      await tester.pumpAndSettle();
    }
  });

  _testApp('a Mieru profile is saved from the editor and shown in the list', (tester) async {
    final container = await _pumpApp(tester);
    appRouter.push('/profile/new?protocol=mieru');
    await tester.pumpAndSettle();
    Future<void> fill(String label, String value) => tester.enterText(
        find.descendant(of: find.ancestor(of: find.text(label), matching: find.byType(TextFormField)), matching: find.byType(EditableText)),
        value);
    await fill('Profil adı', 'Deneme');
    await fill('Sunucu adresi', '203.0.113.9');
    await fill('Kullanıcı adı', 'u');
    await fill('Parola', 'p');
    await tester.tap(find.text('Profili ekle'));
    await tester.pumpAndSettle();
    final saved = container.read(configListProvider).single;
    expect(saved.protocol, 'mieru');
    expect(saved.port, 2999);
    expect(saved.settings['mieruTransport'], 'TCP');
    expect(find.text('Deneme'), findsWidgets);
  });
}
