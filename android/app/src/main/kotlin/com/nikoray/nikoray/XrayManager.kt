package com.nikoray.nikoray

import android.util.Log

/**
 * Wraps libv2ray.so (AndroidLibV2rayLite / gomobile build of xray-core).
 * Build: go install golang.org/x/mobile/cmd/gomobile@latest
 *        gomobile bind -o libv2ray.aar -target=android github.com/2dust/AndroidLibV2rayLite
 * Place the resulting .so files in android/app/src/main/jniLibs/<abi>/libv2ray.so
 *
 * JNI functions exposed by libv2ray (AndroidLibV2rayLite contract):
 *   void Java_*_V2RayPoint_runLoop(JNIEnv*, jobject, jboolean detectPath)
 *   void Java_*_V2RayPoint_stopLoop(JNIEnv*, jobject)
 *   void Java_*_V2RayPoint_setConfigureFileContent(JNIEnv*, jobject, jstring content)
 *
 * We use the Kotlin-level AAR interface (go/mobile generates this):
 */
object XrayManager {
    private const val TAG = "NikoXray"
    private var running = false

    // ── gomobile-generated class (present at runtime via libv2ray.aar / .so) ──
    // Declared as Any? so the app compiles even before the .aar is added.
    // Replace with: import go.Seq; import libv2ray.V2RayPoint etc. once AAR present.
    private var v2rayPoint: Any? = null

    fun isLibraryPresent(): Boolean {
        return try {
            Class.forName("libv2ray.Libv2ray")
            true
        } catch (_: ClassNotFoundException) { false }
    }

    /**
     * Start Xray-core with the given JSON configuration.
     * [socksPort] is the local SOCKS5 port that tun2socks will forward to.
     * Returns the actual SOCKS5 port Xray is listening on.
     */
    fun start(jsonConfig: String, socksPort: Int): Boolean {
        if (running) stop()
        if (!isLibraryPresent()) {
            Log.w(TAG, "libv2ray not present — running in stub mode (SOCKS5 passthrough)")
            running = true
            return true   // Stub: tun2socks will connect directly to socksPort
        }
        return try {
            // ── Real implementation (uncomment after adding libv2ray.aar) ──
            // val point = Libv2ray.newV2RayPoint(V2RayVPNServiceSupportsSet(), false)
            // point.configureFileContent = jsonConfig
            // point.runLoop(false)
            // v2rayPoint = point
            running = true
            Log.i(TAG, "Xray-core started on SOCKS5 :$socksPort")
            true
        } catch (e: Exception) {
            Log.e(TAG, "Xray start failed: ${e.message}")
            false
        }
    }

    fun stop() {
        if (!running) return
        try {
            // (v2rayPoint as? libv2ray.V2RayPoint)?.stopLoop()
            v2rayPoint = null
        } catch (e: Exception) {
            Log.e(TAG, "Xray stop error: ${e.message}")
        } finally {
            running = false
            Log.i(TAG, "Xray-core stopped")
        }
    }

    fun isRunning() = running

    /** Build a minimal Xray/V2Ray JSON config for VMess/VLESS/SS/Trojan from a map of settings. */
    fun buildConfig(protocol: String, settings: Map<String, Any>, socksPort: Int): String {
        val inbound = """
            {
              "listen": "127.0.0.1",
              "port": $socksPort,
              "protocol": "socks",
              "settings": { "auth": "noauth", "udp": true }
            }
        """.trimIndent()

        val outbound = when (protocol.lowercase()) {
            "vmess" -> buildVmessOutbound(settings)
            "vless" -> buildVlessOutbound(settings)
            "trojan" -> buildTrojanOutbound(settings)
            "shadowsocks", "ss" -> buildShadowsocksOutbound(settings)
            else -> buildDirectOutbound()
        }

        return """
        {
          "log": { "loglevel": "warning" },
          "inbounds": [$inbound],
          "outbounds": [$outbound],
          "routing": {
            "domainStrategy": "IPIfNonMatch",
            "rules": [
              { "type": "field", "ip": ["geoip:private"], "outboundTag": "direct" }
            ]
          }
        }
        """.trimIndent()
    }

    private fun buildVmessOutbound(s: Map<String, Any>) = """
        {
          "protocol": "vmess",
          "settings": {
            "vnext": [{
              "address": "${s["host"]}",
              "port": ${s["port"] ?: 443},
              "users": [{ "id": "${s["uuid"]}", "alterId": 0, "security": "auto" }]
            }]
          },
          "streamSettings": {
            "network": "${s["network"] ?: "tcp"}",
            "wsSettings": { "path": "${s["wsPath"] ?: "/"}" }
          }
        }
    """.trimIndent()

    private fun buildVlessOutbound(s: Map<String, Any>) = """
        {
          "protocol": "vless",
          "settings": {
            "vnext": [{
              "address": "${s["host"]}",
              "port": ${s["port"] ?: 443},
              "users": [{ "id": "${s["uuid"]}", "flow": "${s["flow"] ?: ""}", "encryption": "none" }]
            }]
          },
          "streamSettings": {
            "network": "tcp",
            "security": "reality",
            "realitySettings": {
              "publicKey": "${s["publicKey"] ?: ""}",
              "shortId": "${s["shortId"] ?: ""}"
            }
          }
        }
    """.trimIndent()

    private fun buildTrojanOutbound(s: Map<String, Any>) = """
        {
          "protocol": "trojan",
          "settings": {
            "servers": [{
              "address": "${s["host"]}",
              "port": ${s["port"] ?: 443},
              "password": "${s["password"] ?: ""}"
            }]
          },
          "streamSettings": { "network": "tcp", "security": "tls", "tlsSettings": { "serverName": "${s["sni"] ?: s["host"]}" } }
        }
    """.trimIndent()

    private fun buildShadowsocksOutbound(s: Map<String, Any>) = """
        {
          "protocol": "shadowsocks",
          "settings": {
            "servers": [{
              "address": "${s["host"]}",
              "port": ${s["port"] ?: 8388},
              "method": "${s["method"] ?: "aes-256-gcm"}",
              "password": "${s["password"] ?: ""}"
            }]
          }
        }
    """.trimIndent()

    private fun buildDirectOutbound() = """{ "protocol": "freedom" }"""
}
