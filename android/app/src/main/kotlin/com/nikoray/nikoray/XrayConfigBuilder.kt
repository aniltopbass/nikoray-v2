package com.nikoray.nikoray

import org.json.JSONArray
import org.json.JSONObject

/**
 * Builds the Xray-core JSON config from a profile (protocol + settings map sent by Flutter)
 * and the user's options (DNS, routing, fragment, mux, hotspot…).
 *
 * Settings keys are the canonical ones written by lib/core/parsers/share_link.dart; legacy
 * keys from older app versions (wsPath, wsHost, vless "security") are still understood.
 */
object XrayConfigBuilder {
    const val TAG_PROXY = "proxy"
    private const val TAG_DIRECT = "direct"
    private const val TAG_BLOCK = "block"
    private const val TAG_DNS = "dns-out"
    const val TAG_FRAGMENT = "fragment"
    private const val TAG_CHAIN = "chain-front"
    private const val TAG_CHAIN_IN = "chain-in"
    private const val TAG_BALANCER = "lb"

    /** Protocols Xray itself can dial, so they can be members of a load-balanced group. */
    private val XRAY_PROTOCOLS = setOf("vmess", "vless", "trojan", "shadowsocks", "socks", "http", "wireguard")
    private val BALANCE_STRATEGIES = setOf("leastPing", "random", "roundRobin")

    private val PRIVATE_CIDRS =
        listOf(
            "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "127.0.0.0/8",
            "169.254.0.0/16", "100.64.0.0/10", "224.0.0.0/4",
            "fc00::/7", "fe80::/10", "::1/128",
        )

    private val VMESS_CIPHERS = setOf("auto", "aes-128-gcm", "chacha20-poly1305", "none", "zero")

    fun build(
        protocol: String,
        s: Map<String, Any?>,
        socksPort: Int,
        httpPort: Int,
        opt: JSONObject,
        pin: CertificatePin = XrayCompat::probeCertificate,
    ): String {
        val p = normalizeProtocol(protocol)
        val custom = if (p == "custom") CustomConfig.parse(str(s, "json")) else null
        val sniff = opt.optBoolean("sniffing", true)

        // ── inbounds ────────────────────────────────────────────────────────
        val inbounds = JSONArray()
        inbounds.put(inbound("socks-in", "socks", "127.0.0.1", socksPort, sniff))
        inbounds.put(inbound("http-in", "http", "127.0.0.1", httpPort, sniff))
        opt.optJSONObject("hotspot")?.takeIf { it.optBoolean("enabled") }?.let { h ->
            inbounds.put(inbound("hotspot-socks", "socks", "0.0.0.0", h.optInt("socksPort", 1080), sniff))
            inbounds.put(inbound("hotspot-http", "http", "0.0.0.0", h.optInt("httpPort", 8080), sniff))
        }

        // A whole custom config keeps its own outbounds, routing and DNS; the app only owns the
        // listeners (an imported text must not be able to open ports) and the log level.
        if (custom != null && custom.has("outbounds")) {
            CustomConfig.drop(custom, "api", "metrics", "log", "inbounds")
            custom
                .put("log", JSONObject().put("loglevel", opt.optString("logLevel", "warning")))
                .put("inbounds", inbounds)
            return XrayCompat.modernize(custom, pin).toString()
        }

        // ── outbounds ───────────────────────────────────────────────────────
        val proxy = outbound(p, s)
        val outbounds = JSONArray().put(proxy)
        outbounds.put(JSONObject().put("tag", TAG_DIRECT).put("protocol", "freedom"))
        outbounds.put(JSONObject().put("tag", TAG_BLOCK).put("protocol", "blackhole"))
        outbounds.put(JSONObject().put("tag", TAG_DNS).put("protocol", "dns"))

        // Proxy chain: reach the server through another profile first (NekoBox "detour").
        // With "inboundPort" (SSH chaining) the front profile is exposed as its own SOCKS
        // inbound instead, and the helper engine dials the SSH server through it.
        var dialTarget: JSONObject = proxy
        var chainInbound = false
        opt.optJSONObject("chain")?.let { ch ->
            val chainProto = normalizeProtocol(ch.optString("protocol"))
            val chainSettings = mutableMapOf<String, Any?>("host" to ch.optString("host"), "port" to ch.optInt("port", 443))
            ch.optJSONObject("settings")?.let { cs -> cs.keys().forEach { k -> chainSettings[k] = cs.get(k) } }
            val front = outbound(chainProto, chainSettings).put("tag", TAG_CHAIN)
            outbounds.put(front)
            val inPort = ch.optInt("inboundPort", 0)
            if (inPort > 0) {
                inbounds.put(inbound(TAG_CHAIN_IN, "socks", "127.0.0.1", inPort, false))
                chainInbound = true
            } else {
                sockopt(proxy).put("dialerProxy", TAG_CHAIN)
            }
            dialTarget = front
        }

        // Load balancing (HTTP Custom "load balance"): extra profiles become outbounds tagged
        // proxy-bN, and a balancer picks among every outbound whose tag starts with "proxy".
        // Not combined with a proxy chain.
        val members = mutableListOf(proxy to s)
        if (opt.optJSONObject("chain") == null && p in XRAY_PROTOCOLS) {
            opt.optJSONObject("balance")?.optJSONArray("members")?.let { arr ->
                for (i in 0 until arr.length()) {
                    val m = arr.optJSONObject(i) ?: continue
                    val mp = normalizeProtocol(m.optString("protocol"))
                    if (mp !in XRAY_PROTOCOLS) continue
                    val ms = mutableMapOf<String, Any?>("host" to m.optString("host"), "port" to m.optInt("port", 443))
                    m.optJSONObject("settings")?.let { st -> st.keys().forEach { k -> ms[k] = st.get(k) } }
                    if (str(ms, "host").isEmpty()) continue
                    val ob = outbound(mp, ms).put("tag", "$TAG_PROXY-b${members.size}")
                    outbounds.put(ob)
                    members.add(ob to ms)
                }
            }
        }
        val balanced = members.size > 1

        // Fragment and noise both live on one freedom outbound that the proxy dials through.
        val frag = opt.optJSONObject("fragment")?.takeIf { it.optBoolean("enabled") }
        val noise = noises(opt.optJSONObject("noise"))
        if ((frag != null || noise != null) && normalizeProtocol(dialTarget.optString("protocol")) != "wireguard") {
            val fs = JSONObject()
            frag?.let {
                fs.put(
                    "fragment",
                    JSONObject()
                        .put("packets", it.optString("packets", "tlshello"))
                        .put("length", it.optString("length", "100-200"))
                        .put("interval", it.optString("interval", "10-20")),
                )
            }
            noise?.let { fs.put("noises", it) }
            outbounds.put(JSONObject().put("tag", TAG_FRAGMENT).put("protocol", "freedom").put("settings", fs))
            sockopt(dialTarget).put("dialerProxy", TAG_FRAGMENT)
            for ((ob, _) in members.drop(1)) {
                if (ob.optString("protocol") != "wireguard") sockopt(ob).put("dialerProxy", TAG_FRAGMENT)
            }
        }

        val mux = opt.optJSONObject("mux")
        if (mux != null && mux.optBoolean("enabled") && custom == null) {
            for ((ob, ms) in members) {
                val mp = ob.optString("protocol")
                val muxAllowed =
                    mp in setOf("vmess", "vless", "trojan", "shadowsocks", "socks", "http") &&
                        str(ms, "flow").isEmpty() && network(ms) != "xhttp"
                if (muxAllowed) {
                    ob.put("mux", JSONObject().put("enabled", true).put("concurrency", mux.optInt("concurrency", 8)))
                }
            }
        }

        // ── dns ─────────────────────────────────────────────────────────────
        val servers = JSONArray()
        opt.optJSONArray("remoteDns")?.let { arr ->
            for (i in 0 until arr.length()) arr.optString(i).takeIf { it.isNotBlank() }?.let { servers.put(it) }
        }
        if (servers.length() == 0) servers.put("1.1.1.1")
        val dns =
            JSONObject()
                .put("servers", servers)
                .put("queryStrategy", if (opt.optBoolean("ipv6")) "UseIP" else "UseIPv4")

        // ── routing ─────────────────────────────────────────────────────────
        val rules = JSONArray()
        if (chainInbound) {
            rules.put(JSONObject().put("type", "field").put("inboundTag", JSONArray().put(TAG_CHAIN_IN)).put("outboundTag", TAG_CHAIN))
        }
        // DNS queries from apps (UDP/53 through the TUN) are answered by Xray's DNS module.
        rules.put(
            JSONObject()
                .put("type", "field")
                .put("inboundTag", JSONArray().put("socks-in"))
                .put("port", "53")
                .put("network", "udp")
                .put("outboundTag", TAG_DNS),
        )
        val geo = opt.optBoolean("geoAvailable")
        if (opt.optBoolean("blockAds") && geo) {
            rules.put(JSONObject().put("type", "field").put("domain", JSONArray().put("geosite:category-ads-all")).put("outboundTag", TAG_BLOCK))
        }
        addListRule(rules, opt.optJSONArray("blockDomains"), TAG_BLOCK, geo)
        if (opt.optBoolean("directTr")) {
            rules.put(JSONObject().put("type", "field").put("domain", JSONArray().put("regexp:\\.tr$")).put("outboundTag", TAG_DIRECT))
            if (geo) rules.put(JSONObject().put("type", "field").put("ip", JSONArray().put("geoip:tr")).put("outboundTag", TAG_DIRECT))
        }
        addListRule(rules, opt.optJSONArray("directDomains"), TAG_DIRECT, geo)
        addListRule(rules, opt.optJSONArray("proxyDomains"), TAG_PROXY, geo)
        val ipRules = (0 until rules.length()).any { i -> rules.getJSONObject(i).has("ip") && i > 0 && !isPrivateRule(rules.getJSONObject(i)) }
        if (opt.optBoolean("bypassLan", true)) {
            rules.put(
                JSONObject().put("type", "field").put("ip", JSONArray(PRIVATE_CIDRS)).put("outboundTag", TAG_DIRECT),
            )
        }

        val routing = JSONObject().put("domainStrategy", if (ipRules) "IPIfNonMatch" else "AsIs").put("rules", rules)
        val root = JSONObject()
            .put("log", JSONObject().put("loglevel", opt.optString("logLevel", "warning")))
            .put("dns", dns)
            .put("inbounds", inbounds)
            .put("outbounds", outbounds)
            .put("routing", routing)
        if (balanced) {
            val bal = opt.optJSONObject("balance")!!
            val strategy = bal.optString("strategy", "leastPing").takeIf { it in BALANCE_STRATEGIES } ?: "leastPing"
            // Rules that send traffic to the proxy now go to the balancer instead.
            for (i in 0 until rules.length()) {
                val r = rules.getJSONObject(i)
                if (r.optString("outboundTag") == TAG_PROXY) {
                    r.remove("outboundTag")
                    r.put("balancerTag", TAG_BALANCER)
                }
            }
            // Everything else (the old implicit default, the first outbound) goes there too.
            rules.put(JSONObject().put("type", "field").put("network", "tcp,udp").put("balancerTag", TAG_BALANCER))
            routing.put(
                "balancers",
                JSONArray().put(
                    JSONObject()
                        .put("tag", TAG_BALANCER)
                        .put("selector", JSONArray().put(TAG_PROXY))
                        .put("strategy", JSONObject().put("type", strategy))
                        .put("fallbackTag", TAG_PROXY),
                ),
            )
            // Every strategy needs the observatory (Xray refuses the balancer without it);
            // it also lets random / roundRobin skip members that are down.
            root.put(
                "observatory",
                JSONObject()
                    .put("subjectSelector", JSONArray().put(TAG_PROXY))
                    .put("probeUrl", bal.optString("probeUrl").ifEmpty { "https://www.gstatic.com/generate_204" })
                    .put("probeInterval", "30s")
                    .put("enableConcurrency", true),
            )
        }
        return XrayCompat.modernize(root, pin).toString()
    }

    // ── inbound ─────────────────────────────────────────────────────────────

    private fun inbound(
        tag: String,
        protocol: String,
        listen: String,
        port: Int,
        sniff: Boolean,
    ): JSONObject {
        val settings = JSONObject()
        if (protocol == "socks") settings.put("auth", "noauth").put("udp", true)
        val o =
            JSONObject()
                .put("tag", tag)
                .put("protocol", protocol)
                .put("listen", listen)
                .put("port", port)
                .put("settings", settings)
        if (sniff) {
            o.put(
                "sniffing",
                JSONObject()
                    .put("enabled", true)
                    .put("destOverride", JSONArray().put("http").put("tls").put("quic"))
                    .put("routeOnly", true),
            )
        }
        return o
    }

    // ── outbound ────────────────────────────────────────────────────────────

    private fun outbound(
        p: String,
        s: Map<String, Any?>,
    ): JSONObject {
        val host = str(s, "host")
        val port = int(s, "port", 443)
        val o = JSONObject().put("tag", TAG_PROXY)
        when (p) {
            "vmess" -> {
                val user =
                    JSONObject()
                        .put("id", str(s, "uuid"))
                        .put("alterId", int(s, "aid", 0))
                        .put("security", vmessCipher(s))
                o.put("protocol", "vmess")
                o.put("settings", JSONObject().put("vnext", JSONArray().put(server(host, port).put("users", JSONArray().put(user)))))
                o.put("streamSettings", stream(p, s))
            }
            "vless" -> {
                val user = JSONObject().put("id", str(s, "uuid")).put("encryption", "none")
                str(s, "flow").takeIf { it.isNotEmpty() }?.let { user.put("flow", it) }
                o.put("protocol", "vless")
                o.put("settings", JSONObject().put("vnext", JSONArray().put(server(host, port).put("users", JSONArray().put(user)))))
                o.put("streamSettings", stream(p, s))
            }
            "trojan" -> {
                o.put("protocol", "trojan")
                o.put("settings", JSONObject().put("servers", JSONArray().put(server(host, port).put("password", str(s, "password")))))
                o.put("streamSettings", stream(p, s))
            }
            "shadowsocks" -> {
                o.put("protocol", "shadowsocks")
                o.put(
                    "settings",
                    JSONObject().put(
                        "servers",
                        JSONArray().put(
                            server(host, port)
                                .put("method", str(s, "method").ifEmpty { "aes-256-gcm" })
                                .put("password", str(s, "password")),
                        ),
                    ),
                )
                o.put("streamSettings", JSONObject().put("network", "tcp").put("sockopt", JSONObject()))
            }
            "socks", "http" -> {
                val srv = server(host, port)
                val user = str(s, "user")
                if (user.isNotEmpty()) {
                    srv.put("users", JSONArray().put(JSONObject().put("user", user).put("pass", str(s, "password"))))
                }
                o.put("protocol", p)
                o.put("settings", JSONObject().put("servers", JSONArray().put(srv)))
                o.put("streamSettings", stream(p, s))
            }
            "wireguard" -> {
                val peer =
                    JSONObject()
                        .put("publicKey", str(s, "publicKey"))
                        .put("endpoint", if (host.contains(':')) "[$host]:$port" else "$host:$port")
                str(s, "preSharedKey").takeIf { it.isNotEmpty() }?.let { peer.put("preSharedKey", it) }
                val wg =
                    JSONObject()
                        .put("secretKey", str(s, "secretKey"))
                        .put("address", JSONArray(splitList(str(s, "address").ifEmpty { "172.16.0.2/32" })))
                        .put("peers", JSONArray().put(peer))
                        .put("mtu", int(s, "mtu", 1420))
                val reserved = splitList(str(s, "reserved")).mapNotNull { it.toIntOrNull() }
                if (reserved.size == 3) wg.put("reserved", JSONArray(reserved))
                o.put("protocol", "wireguard")
                o.put("settings", wg)
            }
            "custom" -> return CustomConfig.parse(str(s, "json")).put("tag", TAG_PROXY)
            else -> throw IllegalArgumentException("Bu sürümde desteklenmeyen protokol: $p")
        }
        return o
    }

    private fun server(
        host: String,
        port: Int,
    ) = JSONObject().put("address", host).put("port", port)

    private fun stream(
        p: String,
        s: Map<String, Any?>,
    ): JSONObject {
        val net = network(s)
        val path = str(s, "path").ifEmpty { str(s, "wsPath") }
        val reqHost = str(s, "reqHost").ifEmpty { str(s, "wsHost") }
        val st = JSONObject()
        when (net) {
            "ws" -> {
                st.put("network", "ws")
                val ws = JSONObject().put("path", path.ifEmpty { "/" })
                if (reqHost.isNotEmpty()) ws.put("host", reqHost).put("headers", JSONObject().put("Host", reqHost))
                st.put("wsSettings", ws)
            }
            "grpc" -> {
                st.put("network", "grpc")
                st.put(
                    "grpcSettings",
                    JSONObject()
                        .put("serviceName", str(s, "serviceName"))
                        .put("multiMode", str(s, "mode") == "multi"),
                )
            }
            "httpupgrade" -> {
                st.put("network", "httpupgrade")
                val hu = JSONObject().put("path", path.ifEmpty { "/" })
                if (reqHost.isNotEmpty()) hu.put("host", reqHost)
                st.put("httpupgradeSettings", hu)
            }
            "xhttp", "splithttp" -> {
                st.put("network", "xhttp")
                val xh = JSONObject().put("path", path.ifEmpty { "/" })
                if (reqHost.isNotEmpty()) xh.put("host", reqHost)
                str(s, "mode").takeIf { it.isNotEmpty() }?.let { xh.put("mode", it) }
                st.put("xhttpSettings", xh)
            }
            "h2", "http" -> {
                st.put("network", "http")
                val h2 = JSONObject().put("path", path.ifEmpty { "/" })
                if (reqHost.isNotEmpty()) h2.put("host", JSONArray().put(reqHost))
                st.put("httpSettings", h2)
            }
            "kcp", "mkcp" -> {
                st.put("network", "kcp")
                val kcp = JSONObject().put("header", JSONObject().put("type", str(s, "headerType").ifEmpty { "none" }))
                str(s, "seed").takeIf { it.isNotEmpty() }?.let { kcp.put("seed", it) }
                st.put("kcpSettings", kcp)
            }
            else -> {
                st.put("network", "tcp")
                if (str(s, "headerType") == "http") {
                    val req =
                        JSONObject()
                            .put("path", JSONArray().put(path.ifEmpty { "/" }))
                            .put("headers", JSONObject().put("Host", JSONArray().put(reqHost.ifEmpty { str(s, "host") })))
                    st.put("tcpSettings", JSONObject().put("header", JSONObject().put("type", "http").put("request", req)))
                }
            }
        }

        val host = str(s, "host")
        val sni = str(s, "sni").ifEmpty { reqHost.ifEmpty { if (isIp(host)) "" else host } }
        val fp = str(s, "fp")
        when (security(p, s)) {
            "tls" -> {
                val tls = JSONObject().put("allowInsecure", bool(s, "allowInsecure"))
                if (sni.isNotEmpty()) tls.put("serverName", sni)
                if (fp.isNotEmpty()) tls.put("fingerprint", fp)
                val alpn = splitList(str(s, "alpn"))
                if (alpn.isNotEmpty()) tls.put("alpn", JSONArray(alpn))
                st.put("security", "tls").put("tlsSettings", tls)
            }
            "reality" -> {
                val r =
                    JSONObject()
                        .put("serverName", sni)
                        .put("publicKey", str(s, "publicKey"))
                        .put("shortId", str(s, "shortId"))
                        .put("fingerprint", fp.ifEmpty { "chrome" })
                str(s, "spiderX").takeIf { it.isNotEmpty() }?.let { r.put("spiderX", it) }
                st.put("security", "reality").put("realitySettings", r)
            }
            else -> st.put("security", "none")
        }
        st.put("sockopt", JSONObject())
        return st
    }

    // ── rules ───────────────────────────────────────────────────────────────

    private fun isPrivateRule(r: JSONObject) = r.optJSONArray("ip")?.optString(0) == PRIVATE_CIDRS[0]

    private fun sockopt(outbound: JSONObject): JSONObject {
        val stream = outbound.optJSONObject("streamSettings") ?: JSONObject().also { outbound.put("streamSettings", it) }
        return stream.optJSONObject("sockopt") ?: JSONObject().also { stream.put("sockopt", it) }
    }

    /** Config for libv2ray measureOutboundDelay: no inbounds, no logging. */
    fun buildForTest(
        protocol: String,
        s: Map<String, Any?>,
        opt: JSONObject,
    ): String {
        // A delay test measures this one profile, never its load-balanced group.
        val testOpt = JSONObject(opt.toString()).apply { remove("balance") }
        val root = JSONObject(build(protocol, s, 0, 0, testOpt))
        root.put("inbounds", JSONArray())
        root.put("log", JSONObject().put("loglevel", "none"))
        return root.toString()
    }

    /**
     * Xray freedom "noises" (HTTP Custom "V2Ray noise"): junk UDP packets sent before the
     * real ones. Option: noise {enabled, type: rand|str|base64, packet, delay}.
     */
    private fun noises(n: JSONObject?): JSONArray? {
        if (n == null || !n.optBoolean("enabled")) return null
        val type = n.optString("type", "rand").takeIf { it in setOf("rand", "str", "base64") } ?: "rand"
        val packet = n.optString("packet").trim().ifEmpty { if (type == "rand") "10-20" else return null }
        return JSONArray().put(
            JSONObject()
                .put("type", type)
                .put("packet", packet)
                .put("delay", n.optString("delay", "10-16").trim().ifEmpty { "10-16" }),
        )
    }

    private fun addListRule(
        rules: JSONArray,
        list: JSONArray?,
        outboundTag: String,
        geo: Boolean,
    ) {
        if (list == null || list.length() == 0) return
        val domains = JSONArray()
        val ips = JSONArray()
        for (i in 0 until list.length()) {
            val raw = list.optString(i).trim()
            if (raw.isEmpty()) continue
            // geo* needs geoip.dat / geosite.dat which are not bundled
            if ((raw.startsWith("geosite:") || raw.startsWith("geoip:")) && !geo) continue
            if (raw.startsWith("geoip:")) {
                ips.put(raw)
                continue
            }
            when {
                Regex("""^[0-9.]+(/\d+)?$""").matches(raw) || (raw.contains(':') && raw.contains('/') && !raw.contains("://")) -> ips.put(raw)
                raw.startsWith("full:") || raw.startsWith("domain:") || raw.startsWith("keyword:") ||
                    raw.startsWith("regexp:") || raw.startsWith("geosite:") -> domains.put(raw)
                else -> domains.put("domain:$raw")
            }
        }
        if (domains.length() > 0) {
            rules.put(JSONObject().put("type", "field").put("domain", domains).put("outboundTag", outboundTag))
        }
        if (ips.length() > 0) {
            rules.put(JSONObject().put("type", "field").put("ip", ips).put("outboundTag", outboundTag))
        }
    }

    // ── helpers ─────────────────────────────────────────────────────────────

    fun normalizeProtocol(p: String) =
        when (p.lowercase()) {
            "ss" -> "shadowsocks"
            "socks5" -> "socks"
            "https" -> "http"
            "wg" -> "wireguard"
            else -> p.lowercase()
        }

    private fun network(s: Map<String, Any?>) = str(s, "network").lowercase().ifEmpty { "tcp" }

    private fun security(
        p: String,
        s: Map<String, Any?>,
    ): String {
        val t = str(s, "tls").lowercase()
        if (t.isNotEmpty()) return if (t == "xtls") "tls" else t
        if (p == "vless") {
            val legacy = str(s, "security").lowercase()
            if (legacy == "tls" || legacy == "reality") return legacy
        }
        return if (p == "trojan") "tls" else "none"
    }

    private fun vmessCipher(s: Map<String, Any?>): String {
        val c = str(s, "cipher")
        if (c.isNotEmpty()) return c
        val legacy = str(s, "security")
        return if (legacy in VMESS_CIPHERS) legacy else "auto"
    }

    private fun isIp(h: String) = Regex("""^[0-9.]+$""").matches(h) || h.contains(':')

    private fun splitList(v: String) = v.split(',', ';', ' ', '\n').map { it.trim() }.filter { it.isNotEmpty() }

    private fun str(
        s: Map<String, Any?>,
        k: String,
    ): String {
        val v = s[k] ?: return ""
        return if (v == JSONObject.NULL) "" else v.toString()
    }

    private fun int(
        s: Map<String, Any?>,
        k: String,
        def: Int,
    ): Int = str(s, k).toDoubleOrNull()?.toInt() ?: def

    private fun bool(
        s: Map<String, Any?>,
        k: String,
    ): Boolean = str(s, k).let { it == "true" || it == "1" }
}
