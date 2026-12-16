import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikoray/core/providers/prefs.dart';
import 'package:nikoray/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('app starts on the connect tab and switches tabs', (tester) async {
    // Desktop platform → no native VPN channel is used.
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    // Phone-sized surface (390 x 844 logical) so the whole home screen is built.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(ProviderScope(
      overrides: [prefsProvider.overrideWithValue(prefs)],
      child: const NikorayApp(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Profil seçilmedi'), findsOneWidget);
    expect(find.text('Bağlı değil'), findsOneWidget);

    await tester.tap(find.text('Profiller'));
    await tester.pumpAndSettle();
    expect(find.text('Henüz profil yok'), findsOneWidget);

    await tester.tap(find.text('Araçlar'));
    await tester.pumpAndSettle();
    expect(find.text('Host denetleyici'), findsOneWidget);

    await tester.tap(find.text('Ayarlar'));
    await tester.pumpAndSettle();
    expect(find.text('Otomatik yeniden bağlan'), findsOneWidget);

    debugDefaultTargetPlatformOverride = null;
  });
}
