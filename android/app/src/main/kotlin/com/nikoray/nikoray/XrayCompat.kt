package com.nikoray.nikoray

import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.InetSocketAddress
import java.net.Socket
import java.security.MessageDigest
import java.security.cert.X509Certificate
import javax.net.ssl.SNIHostName
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocket
import javax.net.ssl.X509TrustManager

/** SHA-256 of the certificate a server shows: (address, port, server name) -> hex, null when it does not answer. */
typealias CertificatePin = (String, Int, String) -> String?

/**
 * Rewrites outbounds for current Xray-core, which refuses options that share links, old custom
 * JSON and XrayConfigBuilder still use: `vnext` / `servers`, `allowInsecure`, mKCP `header` / `seed`.
 */
object XrayCompat {
    private const val PROBE_TIMEOUT_MS = 4000
    private val NESTED = setOf("vmess", "vless", "trojan", "shadowsocks", "socks", "http")

    fun modernize(
        config: JSONObject,
        pin: CertificatePin,
    ): JSONObject {
        val outbounds = config.optJSONArray("outbounds") ?: return config
        for (i in 0 until outbounds.length()) {
            val o = outbounds.optJSONObject(i) ?: continue
            if (o.optString("protocol").lowercase() in NESTED) flatten(o)
            val stream = o.optJSONObject("streamSettings") ?: continue
            transport(stream)
            certificate(stream, o.optJSONObject("settings"), pin)
        }
        return config
    }

    /** settings.vnext[0].users[0] / settings.servers[0].users[0] -> settings. */
    private fun flatten(o: JSONObject) {
        val settings = o.optJSONObject("settings") ?: return
        val server = (settings.remove("vnext") ?: settings.remove("servers")) as? JSONArray ?: return
        val first = server.optJSONObject(0) ?: return
        val user = (first.remove("users") as? JSONArray)?.optJSONObject(0)
        for (part in listOfNotNull(first, user)) part.keys().forEach { settings.put(it, part.get(it)) }
    }

    private fun transport(stream: JSONObject) {
        when (stream.optString("network").lowercase()) {
            "h2", "http" -> throw IllegalArgumentException("HTTP/2 (h2) aktarımı Xray'den kaldırıldı; sunucuda XHTTP veya WebSocket kullanın")
            "kcp", "mkcp" -> kcpMask(stream)
        }
    }

    private fun kcpMask(stream: JSONObject) {
        val kcp = stream.optJSONObject("kcpSettings") ?: return
        if (stream.has("finalmask") || !(kcp.has("header") || kcp.has("seed"))) return
        val header = (kcp.remove("header") as? JSONObject)?.optString("type").orEmpty()
        val seed = kcp.remove("seed")?.toString().orEmpty()
        // The first mask is the innermost one.
        val masks = JSONArray().put(if (seed.isEmpty()) legacyMask() else legacyMask("value" to seed))
        if (header.isNotEmpty() && header != "none") masks.put(legacyMask("header" to header.removeSuffix("-video")))
        stream.put("finalmask", JSONObject().put("udp", masks))
    }

    private fun legacyMask(vararg settings: Pair<String, String>) =
        JSONObject().put("type", "mkcp-legacy").put("settings", JSONObject(settings.toMap()))

    /** "Allow insecure" now means: accept the certificate the server shows right now. */
    private fun certificate(
        stream: JSONObject,
        server: JSONObject?,
        pin: CertificatePin,
    ) {
        val tls = stream.optJSONObject("tlsSettings") ?: return
        val insecure = tls.remove("allowInsecure")?.toString() == "true"
        if (!insecure || server == null || tls.has("pinnedPeerCertSha256")) return
        // Asking directly would show the phone's address to a server meant to be reached through
        // another one. shortcut: a self-signed server behind a chain is refused; probe through the
        // front outbound if that is ever needed.
        val dialer = stream.optJSONObject("sockopt")?.optString("dialerProxy").orEmpty()
        if (dialer.isNotEmpty() && dialer != XrayConfigBuilder.TAG_FRAGMENT) return
        val host = server.optString("address")
        pin(host, server.optInt("port", 443), tls.optString("serverName").ifEmpty { host })
            ?.let { tls.put("pinnedPeerCertSha256", it) }
    }

    /** Handshakes only to read the certificate; nothing is sent over this connection. */
    fun probeCertificate(
        host: String,
        port: Int,
        serverName: String,
    ): String? {
        val trustAll =
            object : X509TrustManager {
                override fun checkClientTrusted(
                    chain: Array<X509Certificate>,
                    authType: String,
                ) = Unit

                override fun checkServerTrusted(
                    chain: Array<X509Certificate>,
                    authType: String,
                ) = Unit

                override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
            }
        val factory = SSLContext.getInstance("TLS").apply { init(null, arrayOf(trustAll), null) }.socketFactory
        return try {
            Socket().use { raw ->
                raw.connect(InetSocketAddress(host, port), PROBE_TIMEOUT_MS)
                raw.soTimeout = PROBE_TIMEOUT_MS
                (factory.createSocket(raw, serverName, port, true) as SSLSocket).use { ssl ->
                    if (serverName.any { it.isLetter() } && ':' !in serverName) {
                        ssl.sslParameters = ssl.sslParameters.apply { serverNames = listOf(SNIHostName(serverName)) }
                    }
                    ssl.startHandshake()
                    MessageDigest.getInstance("SHA-256")
                        .digest(ssl.session.peerCertificates[0].encoded)
                        .joinToString("") { "%02x".format(it) }
                }
            }
        } catch (_: IOException) {
            null // Xray then verifies the certificate as usual
        } catch (_: IllegalArgumentException) {
            null // not a valid server name
        }
    }
}
