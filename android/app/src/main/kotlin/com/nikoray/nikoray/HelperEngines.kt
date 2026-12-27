package com.nikoray.nikoray

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Socket
import java.net.URLEncoder
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import kotlin.concurrent.thread

/**
 * Second-engine support. Protocols Xray cannot speak run in a helper process that
 * exposes SOCKS5 on 127.0.0.1:[HELPER_PORT]; Xray then uses that as its outbound, so
 * routing, DNS, per-app filter and hotspot keep working for every protocol.
 *
 *  - libnikotunnel.so  (native/nikotunnel, Go): SSH · SSH+Payload · SSH+SSL · SSH+WebSocket · SlowDNS
 *  - libsingbox.so     (sing-box CLI):          Hysteria · Hysteria2 · TUIC · AnyTLS · ShadowTLS · sing-box JSON
 *  - libmihomo.so      (mihomo CLI):            Mieru · Trojan-Go
 *  - libnaive.so       (naiveproxy):            NaiveProxy
 *
 * The binaries are packaged as jniLibs so Android extracts them executable.
 */
object HelperEngines {
    private const val TAG = "NikoHelper"
    const val HELPER_PORT = 10810

    /** Xray SOCKS inbound that leads straight to the chain (front) profile, used by SSH chaining. */
    const val CHAIN_PORT = 10811

    @Volatile private var process: Process? = null

    @Volatile private var stopping = false

    var onLog: ((String) -> Unit)? = null

    /** Called when a running helper dies unexpectedly. */
    var onExit: ((String) -> Unit)? = null

    /** The helper binary for [protocol] (`lib<kind>.so`), or null when Xray dials it itself. */
    fun kindFor(
        protocol: String,
        s: Map<String, Any?>,
    ): String? =
        when (protocol.lowercase()) {
            "ssh", "slowdns" -> "nikotunnel"
            "hysteria2", "hy2", "tuic", "udp-custom", "hysteria", "anytls", "shadowtls" -> "singbox"
            "mieru", "trojan-go" -> "mihomo"
            "naive" -> "naive"
            "custom" -> if (CustomConfig.isSingBox(str(s, "json"))) "singbox" else null
            else -> null
        }

    /** These servers may carry no UDP at all, so DNS has to go over TCP. */
    fun needsTcpDns(protocol: String) = protocol.lowercase() in setOf("ssh", "slowdns", "naive", "shadowtls", "http", "https")

    /** Starts the helper and waits until it accepts connections. Returns null or an error message. */
    fun start(
        ctx: Context,
        protocol: String,
        s: Map<String, Any?>,
        opt: JSONObject,
    ): String? {
        stop()
        val kind = kindFor(protocol, s) ?: return null
        val exe = File(ctx.applicationInfo.nativeLibraryDir, "lib$kind.so")
        if (!exe.exists()) return "Bu APK'da $kind motoru yok"
        val cfgFile = File(ctx.filesDir, "$kind.json")
        val config =
            try {
                configFor(kind, protocol, s, opt)
            } catch (e: Exception) {
                return "Profil hatalı: ${e.message}"
            }
        cfgFile.writeText(config)

        val cmd =
            when (kind) {
                "nikotunnel" -> listOf(exe.absolutePath, "-c", cfgFile.absolutePath)
                "mihomo" -> listOf(exe.absolutePath, "-d", File(ctx.filesDir, "mihomo").apply { mkdirs() }.absolutePath, "-f", cfgFile.absolutePath)
                "naive" -> listOf(exe.absolutePath, cfgFile.absolutePath)
                else -> listOf(exe.absolutePath, "run", "-c", cfgFile.absolutePath, "-D", ctx.filesDir.absolutePath, "--disable-color")
            }
        stopping = false
        val p =
            try {
                ProcessBuilder(cmd).directory(ctx.filesDir).redirectErrorStream(kind != "nikotunnel").start()
            } catch (e: Exception) {
                return "Motor başlatılamadı: ${e.message}"
            }
        process = p

        val ready = CountDownLatch(1)
        val error = AtomicReference<String?>(null)
        thread(isDaemon = true, name = "helper-out") {
            try {
                p.inputStream.bufferedReader().forEachLine { line ->
                    if (kind == "nikotunnel") {
                        val j =
                            try {
                                JSONObject(line)
                            } catch (_: Exception) {
                                null
                            }
                        val msg = j?.optString("m").orEmpty()
                        when (j?.optString("t")) {
                            "ready" -> ready.countDown()
                            "error" -> {
                                error.compareAndSet(null, msg)
                                onLog?.invoke("[SSH] $msg")
                                ready.countDown()
                            }
                            "reconnecting" -> onLog?.invoke("[SSH] Bağlantı koptu, yeniden bağlanılıyor…")
                            "connected" -> onLog?.invoke("[SSH] Bağlı: $msg")
                            null -> onLog?.invoke(line)
                            else -> onLog?.invoke("[SSH] $msg")
                        }
                    } else {
                        onLog?.invoke("[$kind] $line")
                    }
                }
            } catch (_: Exception) {
            }
            val code =
                try {
                    p.waitFor()
                } catch (_: Exception) {
                    -1
                }
            if (ready.count > 0L) {
                error.compareAndSet(null, "Motor kapandı (kod $code)")
                ready.countDown()
            } else if (!stopping) {
                onExit?.invoke(error.get() ?: "Tünel motoru durdu (kod $code)")
            }
        }
        if (kind == "nikotunnel") {
            thread(isDaemon = true, name = "helper-err") {
                try {
                    p.errorStream.bufferedReader().forEachLine { onLog?.invoke("[SSH] $it") }
                } catch (_: Exception) {
                }
            }
        } else {
            thread(isDaemon = true, name = "helper-wait") {
                val deadline = System.currentTimeMillis() + 15000
                while (System.currentTimeMillis() < deadline && ready.count > 0L) {
                    if (portOpen(HELPER_PORT)) {
                        ready.countDown()
                        return@thread
                    }
                    Thread.sleep(150)
                }
            }
        }

        val timeout = if (protocol == "slowdns") 90L else 45L
        if (!ready.await(timeout, TimeUnit.SECONDS)) {
            stop()
            return "Motor $timeout sn içinde hazır olmadı"
        }
        error.get()?.let {
            stop()
            return it
        }
        Log.i(TAG, "$kind ready on 127.0.0.1:$HELPER_PORT")
        return null
    }

    fun stop() {
        stopping = true
        val p = process ?: return
        process = null
        try {
            p.outputStream.close()
            p.destroy()
            if (!p.waitFor(1500, TimeUnit.MILLISECONDS)) p.destroyForcibly()
        } catch (_: Exception) {
        }
    }

    private fun portOpen(port: Int): Boolean =
        try {
            Socket().use { it.connect(InetSocketAddress("127.0.0.1", port), 200) }
            true
        } catch (_: Exception) {
            false
        }

    // ── config builders ─────────────────────────────────────────────────────

    internal fun configFor(
        kind: String,
        protocol: String,
        s: Map<String, Any?>,
        opt: JSONObject,
    ): String =
        when (kind) {
            "nikotunnel" -> nikoTunnelConfig(protocol, s, opt)
            "mihomo" -> mihomoConfig(protocol, s)
            "naive" -> naiveConfig(s)
            else -> singBoxConfig(protocol, s)
        }

    private fun str(
        s: Map<String, Any?>,
        k: String,
        def: String = "",
    ): String {
        val v = s[k] ?: return def
        if (v == JSONObject.NULL) return def
        return v.toString().ifEmpty { def }
    }

    private fun int(
        s: Map<String, Any?>,
        k: String,
        def: Int,
    ) = str(s, k).toDoubleOrNull()?.toInt() ?: def

    private fun bool(
        s: Map<String, Any?>,
        k: String,
        def: Boolean = false,
    ): Boolean {
        val v = str(s, k)
        if (v.isEmpty()) return def
        return v == "true" || v == "1"
    }

    /** Resolves a host name in the app process (outside the tunnel); returns "" when it fails. */
    private fun resolve(host: String): String {
        if (host.isEmpty()) return ""
        if (Regex("""^[0-9.]+$""").matches(host) || host.contains(':')) return host
        return try {
            InetAddress.getByName(host).hostAddress ?: ""
        } catch (e: Exception) {
            Log.w(TAG, "resolve $host failed: ${e.message}")
            ""
        }
    }

    private fun firstDns(opt: JSONObject): String {
        val arr = opt.optJSONArray("tunDns")
        if (arr != null) {
            for (i in 0 until arr.length()) {
                val d = arr.optString(i)
                if (Regex("""^\d+\.\d+\.\d+\.\d+$""").matches(d)) return "$d:53"
            }
        }
        return "1.1.1.1:53"
    }

    private fun nikoTunnelConfig(
        protocol: String,
        s: Map<String, Any?>,
        opt: JSONObject,
    ): String {
        val host = str(s, "host")
        // With an upstream (another profile), names are resolved on the far side.
        val upstream = opt.optString("upstream")
        fun addr(h: String) = if (upstream.isEmpty()) resolve(h) else ""
        val ssh =
            JSONObject()
                .put("host", host)
                .put("addr", addr(host))
                .put("port", int(s, "port", 22))
                .put("user", str(s, "user"))
                .put("password", str(s, "password"))
                .put("privateKey", str(s, "privateKey"))
                .put("udpgw", str(s, "udpgw"))
        val root =
            JSONObject()
                .put("mode", if (protocol == "slowdns") "slowdns" else "ssh")
                .put("listen", "127.0.0.1:$HELPER_PORT")
                .put("dns", firstDns(opt))
                .put("ssh", ssh)
                .put("payload", str(s, "payload"))
                .put("ua", str(s, "userAgent"))
                .put("upstream", upstream)
        // Response replacer: one rule per line, "find => replace".
        val rules = JSONArray()
        str(s, "responseRules").lines().forEach { line ->
            val i = line.indexOf("=>")
            if (i > 0) {
                val find = line.substring(0, i).trim()
                if (find.isNotEmpty()) rules.put(JSONObject().put("find", find).put("replace", line.substring(i + 2).trim()))
            }
        }
        root.put("responseRules", rules).put("strictResponse", bool(s, "strictResponse"))
        val proxyHost = str(s, "proxyHost")
        if (proxyHost.isNotEmpty()) {
            root.put(
                "proxy",
                JSONObject().put("host", proxyHost).put("addr", addr(proxyHost)).put("port", int(s, "proxyPort", 8080)),
            )
        }
        root.put(
            "tls",
            JSONObject()
                .put("enabled", bool(s, "ssl"))
                .put("sni", str(s, "sni"))
                .put("insecure", bool(s, "allowInsecure", true))
                .put("afterPayload", bool(s, "sslAfterPayload")),
        )
        if (protocol == "slowdns") {
            root.put(
                "dnstt",
                JSONObject()
                    .put("domain", str(s, "nsDomain"))
                    .put("pubkey", str(s, "pubKey"))
                    .put("transport", str(s, "dnsTransport", "udp"))
                    .put("resolver", str(s, "dnsResolver", "8.8.8.8:53")),
            )
        }
        return root.toString()
    }

    private fun tls(
        s: Map<String, Any?>,
        host: String,
        defaultAlpn: String?,
        insecureDefault: Boolean,
    ): JSONObject {
        val t =
            JSONObject()
                .put("enabled", true)
                .put("server_name", str(s, "sni").ifEmpty { host })
                .put("insecure", bool(s, "allowInsecure", insecureDefault))
        val alpn = str(s, "alpn").split(',').map { it.trim() }.filter { it.isNotEmpty() }
        when {
            alpn.isNotEmpty() -> t.put("alpn", JSONArray(alpn))
            defaultAlpn != null -> t.put("alpn", JSONArray().put(defaultAlpn))
        }
        return t
    }

    private fun utls(fingerprint: String) = JSONObject().put("enabled", true).put("fingerprint", fingerprint)

    private fun singBoxConfig(
        protocol: String,
        s: Map<String, Any?>,
    ): String {
        if (protocol.lowercase() == "custom") return singBoxRoot(CustomConfig.parse(str(s, "json")))
        val host = str(s, "host")
        val ip = resolve(host).ifEmpty { host }
        val port = int(s, "port", 443)
        val out = JSONObject().put("tag", "proxy").put("server", ip).put("server_port", port)
        val extra = JSONArray()
        when (protocol.lowercase()) {
            "hysteria2", "hy2" -> {
                out.put("type", "hysteria2").put("password", str(s, "password"))
                val obfs = str(s, "obfsPassword")
                if (obfs.isNotEmpty()) out.put("obfs", JSONObject().put("type", str(s, "obfs", "salamander")).put("password", obfs))
                val hop = str(s, "ports")
                if (hop.isNotEmpty()) {
                    out.put("server_ports", JSONArray(hop.split(',').map { it.trim().replace('-', ':') }.filter { it.isNotEmpty() }))
                }
                int(s, "upMbps", 0).takeIf { it > 0 }?.let { out.put("up_mbps", it) }
                int(s, "downMbps", 0).takeIf { it > 0 }?.let { out.put("down_mbps", it) }
                out.put("tls", tls(s, host, "h3", false))
            }
            "tuic" -> {
                out.put("type", "tuic")
                    .put("uuid", str(s, "uuid"))
                    .put("password", str(s, "password"))
                    .put("congestion_control", str(s, "congestion", "bbr"))
                    .put("udp_relay_mode", "native")
                    .put("tls", tls(s, host, "h3", false))
            }
            "anytls" -> {
                val tls = tls(s, host, null, false)
                str(s, "fp").takeIf { it.isNotEmpty() }?.let { tls.put("utls", utls(it)) }
                out.put("type", "anytls").put("password", str(s, "password")).put("tls", tls)
            }
            "shadowtls" -> {
                // Shadowsocks inside a ShadowTLS connection; the front outbound owns the server address.
                val version = int(s, "tlsVersion", 3)
                val front =
                    JSONObject()
                        .put("tag", "shadowtls-out")
                        .put("type", "shadowtls")
                        .put("server", ip)
                        .put("server_port", port)
                        .put("version", version)
                        .put("tls", JSONObject().put("enabled", true).put("server_name", str(s, "sni")).put("utls", utls("chrome")))
                if (version > 1) front.put("password", str(s, "tlsPassword"))
                extra.put(front)
                out.remove("server")
                out.remove("server_port")
                out.put("type", "shadowsocks")
                    .put("method", str(s, "method", "aes-128-gcm"))
                    .put("password", str(s, "password"))
                    .put("detour", "shadowtls-out")
                    // ShadowTLS is TCP only; sing-box servers unpack UDP from this.
                    .put("udp_over_tcp", true)
            }
            else -> { // udp-custom / hysteria v1
                out.put("type", "hysteria")
                    .put("auth_str", str(s, "authStr"))
                    .put("up_mbps", int(s, "upMbps", 50))
                    .put("down_mbps", int(s, "downMbps", 100))
                str(s, "obfs").takeIf { it.isNotEmpty() }?.let { out.put("obfs", it) }
                out.put("tls", tls(s, host, "hysteria", true))
            }
        }
        val outbounds = JSONArray().put(out)
        for (i in 0 until extra.length()) outbounds.put(extra.get(i))
        return singBoxRoot(JSONObject().put("outbounds", outbounds))
    }

    /**
     * Makes a runnable config of [root]: a whole sing-box config, or a single outbound.
     * Listeners always come from the app, never from an imported text.
     */
    private fun singBoxRoot(root: JSONObject): String {
        if (!root.has("outbounds")) {
            return singBoxRoot(JSONObject().put("outbounds", JSONArray().put(root.put("tag", "proxy"))))
        }
        CustomConfig.drop(root, "experimental", "services", "log", "inbounds")
        root.keys().asSequence().filter { it.equals("endpoints", ignoreCase = true) }.forEach { key ->
            val endpoints = root.optJSONArray(key) ?: return@forEach
            for (i in 0 until endpoints.length()) endpoints.optJSONObject(i)?.let { CustomConfig.drop(it, "listen_port") }
        }
        root.put("log", JSONObject().put("level", "warn").put("timestamp", false))
        root.put(
            "inbounds",
            JSONArray().put(
                JSONObject().put("type", "socks").put("tag", "socks-in").put("listen", "127.0.0.1").put("listen_port", HELPER_PORT),
            ),
        )
        if (!root.has("dns")) {
            root.put(
                "dns",
                JSONObject().put("servers", JSONArray().put(JSONObject().put("type", "udp").put("tag", "dns-direct").put("server", "1.1.1.1"))),
            )
            val route = root.optJSONObject("route") ?: JSONObject().also { root.put("route", it) }
            route.put("default_domain_resolver", "dns-direct")
        }
        // Reading the interface list needs netlink, which Android denies to apps. Not needed here:
        // the app itself is outside the VPN.
        root.optJSONObject("route")?.apply {
            remove("auto_detect_interface")
            remove("override_android_vpn")
            remove("default_interface")
        }
        return root.toString()
    }

    private fun mihomoConfig(
        protocol: String,
        s: Map<String, Any?>,
    ): String {
        val host = str(s, "host")
        val proxy =
            JSONObject()
                .put("name", "proxy")
                .put("server", resolve(host).ifEmpty { host })
                .put("password", str(s, "password"))
                .put("udp", true)
        if (protocol.lowercase() == "mieru") {
            proxy.put("type", "mieru")
                .put("username", str(s, "user"))
                .put("transport", str(s, "mieruTransport", "TCP"))
                .put("multiplexing", str(s, "multiplexing", "MULTIPLEXING_LOW"))
            // mihomo refuses a proxy that has both.
            val range = str(s, "ports")
            if (range.isEmpty()) proxy.put("port", int(s, "port", 2999)) else proxy.put("port-range", range)
        } else {
            val sni = str(s, "sni").ifEmpty { str(s, "reqHost").ifEmpty { host } }
            proxy.put("type", "trojan")
                .put("port", int(s, "port", 443))
                .put("sni", sni)
                .put("skip-cert-verify", bool(s, "allowInsecure"))
            str(s, "fp").takeIf { it.isNotEmpty() }?.let { proxy.put("client-fingerprint", it) }
            if (str(s, "network") == "ws") {
                proxy.put("network", "ws").put(
                    "ws-opts",
                    JSONObject()
                        .put("path", str(s, "path", "/"))
                        .put("headers", JSONObject().put("Host", str(s, "reqHost").ifEmpty { sni })),
                )
            }
            val method = str(s, "ssMethod")
            if (method.isNotEmpty()) {
                proxy.put("ss-opts", JSONObject().put("enabled", true).put("method", method).put("password", str(s, "ssPassword")))
            }
        }
        // mihomo reads YAML, and JSON is valid YAML.
        return JSONObject()
            .put("socks-port", HELPER_PORT)
            .put("allow-lan", false)
            .put("bind-address", "127.0.0.1")
            .put("mode", "rule")
            .put("log-level", "warning")
            .put("find-process-mode", "off")
            .put("geo-auto-update", false)
            .put("proxies", JSONArray().put(proxy))
            .put("rules", JSONArray().put("MATCH,proxy"))
            .toString()
    }

    private fun naiveConfig(s: Map<String, Any?>): String {
        fun enc(v: String) = URLEncoder.encode(v, "UTF-8").replace("+", "%20")
        val host = str(s, "host")
        val user = str(s, "user")
        val auth = if (user.isEmpty()) "" else "${enc(user)}:${enc(str(s, "password"))}@"
        val target = if (host.contains(':')) "[$host]" else host
        val root =
            JSONObject()
                .put("listen", "socks://127.0.0.1:$HELPER_PORT")
                .put("proxy", "${str(s, "naiveProto", "https")}://$auth$target:${int(s, "port", 443)}")
                .put("log", "")
        val ip = resolve(host)
        if (ip.isNotEmpty() && ip != host) root.put("host-resolver-rules", "MAP $host ${if (ip.contains(':')) "[$ip]" else ip}")
        return root.toString()
    }
}
