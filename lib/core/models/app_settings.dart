/// Everything the user can tune. Persisted as JSON and sent to the native
/// engine as `options` on every connect.
class AppSettings {
  const AppSettings({
    this.autoReconnect = true,
    this.bypassLan = true,
    this.sniffing = true,
    this.remoteDns = '1.1.1.1',
    this.tunDns = '1.1.1.1, 8.8.8.8',
    this.fragment = false,
    this.fragmentPackets = 'tlshello',
    this.fragmentLength = '100-200',
    this.fragmentInterval = '10-20',
    this.mux = false,
    this.muxConcurrency = 8,
    this.ipv6 = false,
    this.mtu = 1500,
    this.appMode = 'all',
    this.apps = const [],
    this.directDomains = const [],
    this.proxyDomains = const [],
    this.blockDomains = const [],
    this.hotspot = false,
    this.hotspotHttpPort = 8080,
    this.hotspotSocksPort = 1080,
    this.logLevel = 'warning',
    this.testUrl = 'https://www.gstatic.com/generate_204',
    this.sniOverride = '',
    this.latencyMode = 'real',
    this.blockAds = false,
    this.directTr = false,
    this.subAutoUpdateHours = 12,
    this.connectOnBoot = false,
  });

  final bool autoReconnect;
  final bool bypassLan;
  final bool sniffing;
  final String remoteDns;
  final String tunDns;
  final bool fragment;
  final String fragmentPackets;
  final String fragmentLength;
  final String fragmentInterval;
  final bool mux;
  final int muxConcurrency;
  final bool ipv6;
  final int mtu;

  /// all | allow (only listed apps use the VPN) | bypass (listed apps skip it)
  final String appMode;
  final List<String> apps;
  final List<String> directDomains;
  final List<String> proxyDomains;
  final List<String> blockDomains;
  final bool hotspot;
  final int hotspotHttpPort;
  final int hotspotSocksPort;
  final String logLevel;
  final String testUrl;

  /// HTTP Custom style global SNI: replaces the profile's SNI when set.
  final String sniOverride;

  /// real (Xray URL test, like NekoBox) | tcp
  final String latencyMode;
  final bool blockAds;
  final bool directTr;
  final int subAutoUpdateHours;
  final bool connectOnBoot;

  static List<String> splitList(String s) =>
      s.split(RegExp(r'[\s,;]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  String get appModeLabel => switch (appMode) {
        'allow' => 'Yalnızca seçilenler',
        'bypass' => 'Seçilenler hariç',
        _ => 'Tüm uygulamalar',
      };

  Map<String, dynamic> toNativeOptions() => {
        'bypassLan': bypassLan,
        'sniffing': sniffing,
        'remoteDns': splitList(remoteDns),
        'tunDns': splitList(tunDns),
        'fragment': {
          'enabled': fragment,
          'packets': fragmentPackets,
          'length': fragmentLength,
          'interval': fragmentInterval,
        },
        'mux': {'enabled': mux, 'concurrency': muxConcurrency},
        'ipv6': ipv6,
        'mtu': mtu,
        'appMode': appMode,
        'apps': apps,
        'directDomains': directDomains,
        'proxyDomains': proxyDomains,
        'blockDomains': blockDomains,
        'hotspot': {
          'enabled': hotspot,
          'httpPort': hotspotHttpPort,
          'socksPort': hotspotSocksPort,
        },
        'logLevel': logLevel,
        'blockAds': blockAds,
        'directTr': directTr,
      };

  AppSettings copyWith({
    bool? autoReconnect,
    bool? bypassLan,
    bool? sniffing,
    String? remoteDns,
    String? tunDns,
    bool? fragment,
    String? fragmentPackets,
    String? fragmentLength,
    String? fragmentInterval,
    bool? mux,
    int? muxConcurrency,
    bool? ipv6,
    int? mtu,
    String? appMode,
    List<String>? apps,
    List<String>? directDomains,
    List<String>? proxyDomains,
    List<String>? blockDomains,
    bool? hotspot,
    int? hotspotHttpPort,
    int? hotspotSocksPort,
    String? logLevel,
    String? testUrl,
    String? sniOverride,
    String? latencyMode,
    bool? blockAds,
    bool? directTr,
    int? subAutoUpdateHours,
    bool? connectOnBoot,
  }) =>
      AppSettings(
        autoReconnect: autoReconnect ?? this.autoReconnect,
        bypassLan: bypassLan ?? this.bypassLan,
        sniffing: sniffing ?? this.sniffing,
        remoteDns: remoteDns ?? this.remoteDns,
        tunDns: tunDns ?? this.tunDns,
        fragment: fragment ?? this.fragment,
        fragmentPackets: fragmentPackets ?? this.fragmentPackets,
        fragmentLength: fragmentLength ?? this.fragmentLength,
        fragmentInterval: fragmentInterval ?? this.fragmentInterval,
        mux: mux ?? this.mux,
        muxConcurrency: muxConcurrency ?? this.muxConcurrency,
        ipv6: ipv6 ?? this.ipv6,
        mtu: mtu ?? this.mtu,
        appMode: appMode ?? this.appMode,
        apps: apps ?? this.apps,
        directDomains: directDomains ?? this.directDomains,
        proxyDomains: proxyDomains ?? this.proxyDomains,
        blockDomains: blockDomains ?? this.blockDomains,
        hotspot: hotspot ?? this.hotspot,
        hotspotHttpPort: hotspotHttpPort ?? this.hotspotHttpPort,
        hotspotSocksPort: hotspotSocksPort ?? this.hotspotSocksPort,
        logLevel: logLevel ?? this.logLevel,
        testUrl: testUrl ?? this.testUrl,
        sniOverride: sniOverride ?? this.sniOverride,
        latencyMode: latencyMode ?? this.latencyMode,
        blockAds: blockAds ?? this.blockAds,
        directTr: directTr ?? this.directTr,
        subAutoUpdateHours: subAutoUpdateHours ?? this.subAutoUpdateHours,
        connectOnBoot: connectOnBoot ?? this.connectOnBoot,
      );

  Map<String, dynamic> toJson() => {
        'autoReconnect': autoReconnect,
        'bypassLan': bypassLan,
        'sniffing': sniffing,
        'remoteDns': remoteDns,
        'tunDns': tunDns,
        'fragment': fragment,
        'fragmentPackets': fragmentPackets,
        'fragmentLength': fragmentLength,
        'fragmentInterval': fragmentInterval,
        'mux': mux,
        'muxConcurrency': muxConcurrency,
        'ipv6': ipv6,
        'mtu': mtu,
        'appMode': appMode,
        'apps': apps,
        'directDomains': directDomains,
        'proxyDomains': proxyDomains,
        'blockDomains': blockDomains,
        'hotspot': hotspot,
        'hotspotHttpPort': hotspotHttpPort,
        'hotspotSocksPort': hotspotSocksPort,
        'logLevel': logLevel,
        'testUrl': testUrl,
        'sniOverride': sniOverride,
        'latencyMode': latencyMode,
        'blockAds': blockAds,
        'directTr': directTr,
        'subAutoUpdateHours': subAutoUpdateHours,
        'connectOnBoot': connectOnBoot,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    const d = AppSettings();
    List<String> list(String k, List<String> def) =>
        (j[k] as List?)?.map((e) => e.toString()).toList() ?? def;
    return AppSettings(
      autoReconnect: j['autoReconnect'] as bool? ?? d.autoReconnect,
      bypassLan: j['bypassLan'] as bool? ?? d.bypassLan,
      sniffing: j['sniffing'] as bool? ?? d.sniffing,
      remoteDns: j['remoteDns'] as String? ?? d.remoteDns,
      tunDns: j['tunDns'] as String? ?? d.tunDns,
      fragment: j['fragment'] as bool? ?? d.fragment,
      fragmentPackets: j['fragmentPackets'] as String? ?? d.fragmentPackets,
      fragmentLength: j['fragmentLength'] as String? ?? d.fragmentLength,
      fragmentInterval: j['fragmentInterval'] as String? ?? d.fragmentInterval,
      mux: j['mux'] as bool? ?? d.mux,
      muxConcurrency: (j['muxConcurrency'] as num?)?.toInt() ?? d.muxConcurrency,
      ipv6: j['ipv6'] as bool? ?? d.ipv6,
      mtu: (j['mtu'] as num?)?.toInt() ?? d.mtu,
      appMode: j['appMode'] as String? ?? d.appMode,
      apps: list('apps', d.apps),
      directDomains: list('directDomains', d.directDomains),
      proxyDomains: list('proxyDomains', d.proxyDomains),
      blockDomains: list('blockDomains', d.blockDomains),
      hotspot: j['hotspot'] as bool? ?? d.hotspot,
      hotspotHttpPort: (j['hotspotHttpPort'] as num?)?.toInt() ?? d.hotspotHttpPort,
      hotspotSocksPort: (j['hotspotSocksPort'] as num?)?.toInt() ?? d.hotspotSocksPort,
      logLevel: j['logLevel'] as String? ?? d.logLevel,
      testUrl: j['testUrl'] as String? ?? d.testUrl,
      sniOverride: j['sniOverride'] as String? ?? d.sniOverride,
      latencyMode: j['latencyMode'] as String? ?? d.latencyMode,
      blockAds: j['blockAds'] as bool? ?? d.blockAds,
      directTr: j['directTr'] as bool? ?? d.directTr,
      subAutoUpdateHours: (j['subAutoUpdateHours'] as num?)?.toInt() ?? d.subAutoUpdateHours,
      connectOnBoot: j['connectOnBoot'] as bool? ?? d.connectOnBoot,
    );
  }
}
