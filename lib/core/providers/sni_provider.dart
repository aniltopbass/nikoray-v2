import 'package:flutter_riverpod/flutter_riverpod.dart';

// Global SNI override — if non-empty, replaces the config's own SNI on every connect
final sniOverrideProvider = StateProvider<String>((ref) => '');
