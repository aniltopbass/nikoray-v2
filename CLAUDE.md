# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

NikoRay ("All-In-One Tunnel VPN") is a Flutter VPN client for Android, part of the
Nikador VPN brand. The goal is feature parity with HTTP Custom, NekoBox, NPV Tunnel
and NetMod. Flutter (Dart, Riverpod, go_router) draws the UI; the tunnel itself runs in
native Android code (Kotlin) plus two helper engines (a Go binary and sing-box).

- Package / applicationId: `com.nikoray.nikoray`, Dart package name: `nikoray`
- UI text is Turkish. Code, comments and commit messages are English.
- Only Android has a VPN implementation. `ios/` is the untouched `flutter create`
  scaffold, and `VpnChannel.isSupported` is false everywhere except Android.
- `README.md` is still the default Flutter template; this file is the real overview.

## Branches

- `nikoray-pro`: the active branch. All current work (new UI, helper engines, CI) is
  here. Base new work on it unless told otherwise.
- `main`: older v1 state (ends at the Dec 6, 2026 IPv6 route fix). It has no CI, no
  `native/` and the old screen set.
- `ci-shots`: written by CI (force-pushed screenshots). Never commit to it by hand.

## Commands

Toolchain used by CI: Flutter 3.38.10 (stable), Go 1.24, Java 17. Android Gradle
Plugin 8.11.1, Kotlin 2.2.20, Gradle 8.14, compileSdk 36, targetSdk 35.

```bash
flutter pub get
flutter analyze --no-fatal-infos   # same flags as CI
flutter test                       # test/*.dart
cd android && ./gradlew :app:testDebugUnitTest   # Kotlin engine configs (after one flutter build)
flutter test test/share_link_test.dart   # one file

# Go helper engine (SSH family + SlowDNS)
cd native/nikotunnel && go vet ./... && go test -count=1 -v ./...

# Release APKs, one per ABI (needs the native parts below first)
flutter build apk --release --split-per-abi

# Screenshot build with sample data (web target is only created in CI)
flutter build web --release --no-web-resources-cdn --dart-define=NK_SHOTS=true
python tool/shots.py build/web shots
```

### Native parts an APK needs (not in git)

`.gitignore` excludes these; CI fetches or builds them in the `apk` job of
`.github/workflows/ci.yml`. Copy those steps when building locally.

- `android/app/libs/libv2ray.aar`: Xray-core from 2dust/AndroidLibXrayLite, pinned in CI
  (`XRAY_LITE_VERSION` + SHA-256) because Xray drops config options in ordinary releases.
  Without it the app builds in stub mode (see `XrayManager.isLibraryPresent`).
- `android/app/src/main/jniLibs/<abi>/libnikotunnel.so`: `native/nikotunnel` built with
  `CGO_ENABLED=0 GOOS=linux GOARCH=<arch>` (arm64, arm with GOARM=7, amd64).
- `android/app/src/main/jniLibs/<abi>/libsingbox.so`: the sing-box CLI binary
  (`SING_BOX_VERSION` in CI, currently 1.14.8), renamed.
- `jniLibs/<abi>/libmihomo.so`: the mihomo Android binary (`MIHOMO_VERSION`), and
  `libnaive.so` from the official naiveproxy plugin APK (`NAIVE_VERSION`). Both are checked
  against pinned SHA-256 sums in CI; update the sums with the version.
- `libtun2socks.so` (hev-socks5-tunnel) *is* committed for arm64-v8a, armeabi-v7a, x86_64.

Release signing reads `android/key.properties`; without it the release build falls
back to the debug key so CI still produces an installable APK. Never commit
`key.properties` or a keystore.

## CI (`.github/workflows/ci.yml`)

Runs only on push to `nikoray-pro` (and manual dispatch), not on pull requests.

- `analyze`: `flutter analyze --no-fatal-infos` + `flutter test`
- `engine`: Go vet/test in `native/nikotunnel`, then `sing-box check` on each file in
  `tool/singbox-fixtures/`
- `shots`: web build with `NK_SHOTS=true`, Playwright screenshots of every route in
  `tool/shots_routes.txt`, force-pushed to `ci-shots`
- `apk` (after analyze + engine): builds split APKs and replaces the
  `nikoray-pro-test` pre-release each run

## Architecture

```
lib/
  main.dart                 loads SharedPreferences, overrides prefsProvider, runs NikorayApp
  core/
    demo.dart               kShots flag + sample data for screenshot builds only
    models/                 VpnConfig, AppSettings, Subscription, protocol list
                            (protocols.dart: label, code, engine of every protocol)
    parsers/                share_link.dart (vmess/vless/trojan/ss/socks/wg/ssh/... links),
                            config_formats.dart (Clash YAML, sing-box JSON, seller lines),
                            custom_json.dart ("Özel JSON" profiles),
                            darktunnel.dart (.dark / .dark.backup unlocked codec)
    providers/              Riverpod StateNotifierProviders (configs, groups, connection,
                            settings, subscriptions, latency, sni) + prefs.dart
    router/app_router.dart  go_router: / is the profile list, everything else is
                            pushed on top of it from the drawer
    services/               vpn_channel.dart (platform bridge), locked_profiles.dart
                            (.nkr files), backup, geo_data, net_tools
    theme/                  tokens.dart (NkColors etc., flat NekoBox-like look), app_theme.dart
    utils/format.dart
  features/<screen>/        shell (drawer), home (connection bar, status sheet), profiles
                            (list, groups, editor), tools, settings, logs, about
  shared/ui/components.dart shared Nk* widgets (NkScaffold, NkGlass, NkTile, NkField, ...)
android/app/src/main/kotlin/
  com/nikoray/nikoray/
    NikoVpnPlugin.kt        MethodChannel com.nikoray/vpn + EventChannel com.nikoray/vpn_events
    NikoVpnService.kt       VpnService: TUN, foreground notification, start/stop
    XrayConfigBuilder.kt    builds the Xray JSON (inbounds, outbound, routing, DNS)
    XrayCompat.kt           rewrites options current Xray refuses (vnext/servers, allowInsecure ->
                            pinned certificate, mKCP header/seed -> finalmask)
    XrayManager.kt          runs Xray through libv2ray.aar via reflection
    Tun2SocksManager.kt     hev tun2socks: TUN fd -> Xray SOCKS5
    HelperEngines.kt        starts libnikotunnel / libsingbox / libmihomo / libnaive as child
                            processes and builds their configs
    CustomConfig.kt         tells Xray from sing-box text in "Özel JSON" profiles
    NikoTileService.kt      Quick Settings tile; boot receiver in AndroidManifest
  hev/htproxy/TProxyService.kt   JNI binding for libtun2socks.so
native/nikotunnel/          Go engine: SSH (direct, payload, SSL/SNI, WebSocket), SlowDNS
                            (vendored dnstt in internal/), SOCKS5 + badvpn-udpgw
tool/                       shots.py, shots_routes.txt, singbox-fixtures/*.json
test/                       share_link_test, formats_test, protocols_test, groups_test,
                            darktunnel_test, widget_test (smoke, opens the editor of every protocol)
```

### Data path

TUN (NikoVpnService) -> tun2socks -> Xray SOCKS5 inbound on 127.0.0.1:10808 -> outbound.
Xray also exposes an HTTP proxy on 127.0.0.1:10809 used for URL/delay tests and the
"through the tunnel" tools. Protocols Xray cannot speak go through a helper engine
that listens on SOCKS5 127.0.0.1:10810, and Xray uses it as its outbound, so routing,
DNS, per-app rules and hotspot behave the same for every protocol:

- `nikotunnel`: `ssh`, `slowdns`
- `singbox`: `hysteria2`/`hy2`, `tuic`, `hysteria`, `udp-custom`, `anytls`, `shadowtls`, sing-box `custom`
- `mihomo`: `mieru`, `trojan-go`
- `naive`: `naive` (TCP only)

The Android sing-box release is built without `with_naive_outbound`, hence the separate naive
binary. `custom` profiles hold a whole Xray/sing-box config or one outbound; the app always
replaces their inbounds. Servers that may lack UDP get DNS over TCP (`HelperEngines.needsTcpDns`).

SSH chaining (an SSH profile with `chainVia`): Xray starts first and exposes the front
profile as a SOCKS inbound on 127.0.0.1:10811 (`HelperEngines.CHAIN_PORT`, tag `chain-in`);
nikotunnel then dials the SSH server through it (`upstream` in its config).

Load balancing (a profile's `balanceWith` / `balanceStrategy` settings): the other Xray
profiles become extra outbounds tagged `proxy-b1`, `proxy-b2`…, and an Xray balancer (`lb`,
selector `proxy`, with an observatory) takes every rule that used to go to `proxy` plus a
final catch-all rule. Not combined with a chain or a helper-engine protocol. Keep other
outbound tags from starting with `proxy`, or the balancer will pick them too.

These ports are hard-coded on both sides (`VpnChannel.localHttpPort`,
`NikoVpnService.SOCKS5_PORT/HTTP_PORT`, `HelperEngines.HELPER_PORT/CHAIN_PORT`). Change them together.

### Flutter side

- State: `StateNotifier` + `StateNotifierProvider` (flutter_riverpod 2.x). Follow that
  pattern rather than mixing in another state library.
- Persistence: SharedPreferences, read synchronously through `prefsProvider`. Keys are
  `configs_v2`, `settings_v2`, `subscriptions_v2`, `groups_v1`; renaming one drops users' saved data.
- `VpnConfig.settings` is a free-form map. Keys starting with `_` (`_locked`, `_expire`,
  `_lockNote`) are app-internal metadata, not protocol fields.
- Locked profiles (`.nkr`, AES-GCM, optional HWID/expiry): their server details must
  stay hidden, and they must not be editable, shareable or exportable as links.
- Use the `Nk*` widgets and `NkColors` tokens for new UI instead of raw Material styling.
- Screenshot mode: `kShots` (`--dart-define=NK_SHOTS=true`) swaps in `Demo` sample data
  and honours `?demo=` / `?sheet=` query params on routes. When you add a screen or
  sheet, add it to `tool/shots_routes.txt`. Demo data uses documentation IPs/domains only.

## Things to keep in mind

- `XrayManager` calls libv2ray through reflection on purpose (the gomobile API changes
  between AAR releases). Don't replace it with direct calls.
- `hev/htproxy/TProxyService` package and class names must match the JNI library;
  don't move or rename them.
- Helper engines are executables packaged as `lib*.so` so Android extracts them; this
  needs `useLegacyPackaging = true` in `android/app/build.gradle.kts`.
- The IPv6 route is deliberately left off the TUN so dual-stack sites fall back to
  IPv4 (commit on Dec 6, 2026).
- When adding a protocol: Dart model/parser + editor fields + `XrayConfigBuilder` (or
  `HelperEngines.kindFor` and its config) + tests in `test/` and `android/app/src/test/`; for sing-box protocols also add a
  fixture in `tool/singbox-fixtures/`.
- Commit messages follow Conventional Commits (`feat(ui): ...`, `fix(android): ...`, `ci: ...`).

## Known gaps

- No Dart tests for providers or the native bridge; Kotlin tests cover engine configs only.
- iOS has no VPN implementation.
- `analysis_options.yaml` is the default `flutter_lints` set with no custom rules.
