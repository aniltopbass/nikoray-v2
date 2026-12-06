package com.nikoray.nikoray

import android.util.Log

object XrayManager {
    private const val TAG = "NikoXray"
    private var running = false

    // Kept for API compatibility — addDisallowedApplication(packageName) in the TUN builder
    // already routes our process's sockets outside the TUN, so protect() is a no-op here.
    var protectFd: ((Int) -> Boolean)? = null

    // Gomobile-generated class from libv2ray.aar.
    // Declared as Any? so the file compiles in stub mode before the AAR was added.
    private var coreController: Any? = null

    fun isLibraryPresent(): Boolean =
        try {
            Class.forName("libv2ray.Libv2ray")
            true
        } catch (_: ClassNotFoundException) {
            false
        }

    /**
     * CoreCallbackHandler implementation for the new AndroidLibV2rayLite API.
     * libv2ray calls Startup/Shutdown for lifecycle events and OnEmitStatus for log lines.
     * Socket protection is NOT required here — NikoVpnService excludes our UID via
     * addDisallowedApplication(packageName) so all our outbound sockets bypass the TUN.
     */
    private class NikoCallbackHandler : libv2ray.CoreCallbackHandler {
        override fun startup(): Long {
            Log.i("NikoXray", "Core started")
            return 0
        }

        override fun shutdown(): Long {
            Log.i("NikoXray", "Core stopped")
            return 0
        }

        override fun onEmitStatus(
            p0: Long,
            p1: String?,
        ): Long {
            Log.d("NikoXray", "[$p0] $p1")
            return 0
        }
    }

    fun start(
        jsonConfig: String,
        socksPort: Int,
    ): Boolean {
        if (running) stop()
        Log.d(TAG, "Config JSON (first 600 chars):\n${jsonConfig.take(600)}")
        if (!isLibraryPresent()) {
            Log.w(TAG, "libv2ray not present — stub mode")
            running = true
            return true
        }
        return try {
            val ctrl = libv2ray.Libv2ray.newCoreController(NikoCallbackHandler())
            ctrl.startLoop(jsonConfig)
            coreController = ctrl
            running = true
            Log.i(TAG, "Xray-core started on SOCKS5 :$socksPort")
            true
        } catch (e: Exception) {
            Log.e(TAG, "Xray start FAILED: ${e.message}\nConfig: ${jsonConfig.take(300)}")
            false
        }
    }

    fun stop() {
        if (!running) return
        try {
            (coreController as? libv2ray.CoreController)?.stopLoop()
            coreController = null
        } catch (e: Exception) {
            Log.e(TAG, "Xray stop error: ${e.message}")
        } finally {
            running = false
            Log.i(TAG, "Xray-core stopped")
        }
    }

    fun isRunning() = running

    /** Build a minimal Xray/V2Ray JSON config for VMess/VLESS/SS/Trojan from a map of settings. */
    fun buildConfig(
        protocol: String,
        settings: Map<String, Any>,
        socksPort: Int,
    ): String {
        val inbound =
            """
            {
              "listen": "127.0.0.1",
              "port": $socksPort,
              "protocol": "socks",
              "settings": { "auth": "noauth", "udp": true }
            }
            """.trimIndent()

        val proxyOutbound =
            when (protocol.lowercase()) {
                "vmess" -> buildVmessOutbound(settings)
                "vless" -> buildVlessOutbound(settings)
                "trojan" -> buildTrojanOutbound(settings)
                "shadowsocks", "ss" -> buildShadowsocksOutbound(settings)
                else -> """{ "protocol": "freedom", "tag": "proxy" }"""
            }

        // "direct" outbound is always required — routing rules reference it for private IPs
        val directOutbound = """{ "protocol": "freedom", "tag": "direct" }"""
        val blockOutbound = """{ "protocol": "blackhole", "tag": "block" }"""

        return """
            {
              "log": { "loglevel": "warning" },
              "inbounds": [$inbound],
              "outbounds": [$proxyOutbound, $directOutbound, $blockOutbound],
              "routing": {
                "domainStrategy": "IPIfNonMatch",
                "rules": [
                  { "type": "field", "ip": ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "127.0.0.0/8", "169.254.0.0/16", "fc00::/7", "fe80::/10", "::1/128"], "outboundTag": "direct" }
                ]
              }
            }
            """.trimIndent()
    }

    private fun buildVmessOutbound(s: Map<String, Any>): String {
        val host = s["host"]?.toString() ?: ""
        val port = s["port"]?.toString()?.toIntOrNull() ?: 443
        val uuid = s["uuid"]?.toString() ?: ""
        val aid = s["aid"]?.toString()?.toIntOrNull() ?: 0
        val scy = s["security"]?.toString()?.takeIf { it.isNotEmpty() } ?: "auto"
        val network = s["network"]?.toString()?.takeIf { it.isNotEmpty() } ?: "tcp"
        val wsPath = s["wsPath"]?.toString()?.takeIf { it.isNotEmpty() } ?: "/"
        val wsHost = s["wsHost"]?.toString() ?: ""
        val tls = s["tls"]?.toString() ?: ""
        val sni = s["sni"]?.toString()?.takeIf { it.isNotEmpty() } ?: wsHost.takeIf { it.isNotEmpty() } ?: host
        val fp = s["fp"]?.toString() ?: ""
        val alpn = s["alpn"]?.toString() ?: ""

        val streamSecurity = if (tls == "tls") "tls" else "none"

        val tlsSettings =
            if (streamSecurity == "tls") {
                """
            "tlsSettings": {
              "serverName": "$sni",
              "allowInsecure": false,
              "fingerprint": "$fp",
              "alpn": [${if (alpn.isNotEmpty()) alpn.split(",").joinToString(",") { "\"$it\"" } else ""}]
            },"""
            } else {
                ""
            }

        val wsSettings =
            if (network == "ws") {
                """
            "wsSettings": {
              "path": "$wsPath",
              "headers": { "Host": "$wsHost" }
            },"""
            } else {
                ""
            }

        return """
            {
              "protocol": "vmess",
              "settings": {
                "vnext": [{
                  "address": "$host",
                  "port": $port,
                  "users": [{ "id": "$uuid", "alterId": $aid, "security": "$scy" }]
                }]
              },
              "streamSettings": {
                "network": "$network",
                "security": "$streamSecurity",
                $tlsSettings
                $wsSettings
                "sockopt": {}
              },
              "tag": "proxy"
            }
            """.trimIndent()
    }

    private fun buildVlessOutbound(s: Map<String, Any>): String {
        val host = s["host"]?.toString() ?: ""
        val port = s["port"]?.toString()?.toIntOrNull() ?: 443
        val uuid = s["uuid"]?.toString() ?: ""
        val flow = s["flow"]?.toString() ?: ""
        val security = s["security"]?.toString() ?: "none"
        val network = s["network"]?.toString()?.takeIf { it.isNotEmpty() } ?: "tcp"
        val sni = s["sni"]?.toString() ?: host
        val pbk = s["publicKey"]?.toString() ?: ""
        val sid = s["shortId"]?.toString() ?: ""
        val fp = s["fp"]?.toString() ?: ""
        val wsPath = s["wsPath"]?.toString() ?: "/"
        val wsHost = s["wsHost"]?.toString() ?: ""
        val allowInsecure = s["allowInsecure"]?.toString() == "true"

        val securityBlock =
            when (security) {
                "reality" -> {
                    """
              "security": "reality",
              "realitySettings": {
                "serverName": "$sni",
                "publicKey": "$pbk",
                "shortId": "$sid",
                "fingerprint": "$fp"
              }"""
                }

                "tls" -> {
                    """
              "security": "tls",
              "tlsSettings": {
                "serverName": "$sni",
                "fingerprint": "$fp",
                "allowInsecure": $allowInsecure
              }"""
                }

                else -> {
                    """"security": "none""""
                }
            }

        val wsBlock =
            if (network == "ws") {
                """
            "wsSettings": { "path": "$wsPath", "headers": { "Host": "$wsHost" } }"""
            } else {
                ""
            }

        return """
            {
              "protocol": "vless",
              "settings": {
                "vnext": [{
                  "address": "$host",
                  "port": $port,
                  "users": [{ "id": "$uuid", "flow": "$flow", "encryption": "none" }]
                }]
              },
              "streamSettings": {
                "network": "$network",
                $securityBlock
                ${if (wsBlock.isNotEmpty()) ", $wsBlock" else ""}
              },
              "tag": "proxy"
            }
            """.trimIndent()
    }

    private fun buildTrojanOutbound(s: Map<String, Any>): String {
        val host = s["host"]?.toString() ?: ""
        val port = s["port"]?.toString()?.toIntOrNull() ?: 443
        val password = s["password"]?.toString() ?: ""
        val sni = s["sni"]?.toString()?.takeIf { it.isNotEmpty() } ?: host
        return """
            {
              "protocol": "trojan",
              "settings": {
                "servers": [{
                  "address": "$host",
                  "port": $port,
                  "password": "$password"
                }]
              },
              "streamSettings": {
                "network": "tcp",
                "security": "tls",
                "tlsSettings": { "serverName": "$sni", "allowInsecure": false }
              },
              "tag": "proxy"
            }
            """.trimIndent()
    }

    private fun buildShadowsocksOutbound(s: Map<String, Any>): String {
        val host = s["host"]?.toString() ?: ""
        val port = s["port"]?.toString()?.toIntOrNull() ?: 8388
        val method = s["method"]?.toString() ?: "aes-256-gcm"
        val password = s["password"]?.toString() ?: ""
        return """
            {
              "protocol": "shadowsocks",
              "settings": {
                "servers": [{
                  "address": "$host",
                  "port": $port,
                  "method": "$method",
                  "password": "$password"
                }]
              },
              "tag": "proxy"
            }
            """.trimIndent()
    }

    private fun buildDirectOutbound() = """{ "protocol": "freedom" }"""
}
