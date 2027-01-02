package com.nikoray.nikoray

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class EngineConfigTest {
    private fun config(
        protocol: String,
        vararg settings: Pair<String, Any?>,
    ): JSONObject {
        val s = mapOf("host" to "203.0.113.5", "port" to 443) + settings
        val kind = requireNotNull(HelperEngines.kindFor(protocol, s))
        return JSONObject(HelperEngines.configFor(kind, protocol, s, JSONObject()))
    }

    private fun JSONObject.first(list: String) = getJSONArray(list).getJSONObject(0)

    @Test
    fun `every helper protocol has an engine and Xray protocols have none`() {
        val expected =
            mapOf(
                "ssh" to "nikotunnel", "slowdns" to "nikotunnel",
                "hysteria" to "singbox", "hysteria2" to "singbox", "tuic" to "singbox", "udp-custom" to "singbox",
                "anytls" to "singbox", "shadowtls" to "singbox",
                "mieru" to "mihomo", "trojan-go" to "mihomo", "naive" to "naive",
                "vless" to null, "vmess" to null, "trojan" to null, "shadowsocks" to null, "wireguard" to null,
            )
        expected.forEach { (p, kind) -> assertEquals(p, kind, HelperEngines.kindFor(p, emptyMap())) }
    }

    @Test
    fun `ShadowTLS puts the server on the front outbound`() {
        val c = config("shadowtls", "sni" to "www.example.com", "password" to "ss", "tlsPassword" to "tls", "tlsVersion" to "3")
        val ss = c.first("outbounds")
        val front = c.getJSONArray("outbounds").getJSONObject(1)
        assertFalse(ss.has("server"))
        assertEquals(front.getString("tag"), ss.getString("detour"))
        assertEquals("203.0.113.5", front.getString("server"))
        assertEquals(3, front.getInt("version"))
        assertEquals("proxy", c.getJSONObject("route").optString("final", ss.getString("tag")))
    }

    @Test
    fun `Mieru uses either a port or a range`() {
        val single = config("mieru", "port" to 2999).first("proxies")
        assertEquals(2999, single.getInt("port"))
        assertFalse(single.has("port-range"))
        val range = config("mieru", "ports" to "2090-2099").first("proxies")
        assertEquals("2090-2099", range.getString("port-range"))
        assertFalse(range.has("port"))
    }

    @Test
    fun `Trojan-Go adds WebSocket and the Shadowsocks layer only when set`() {
        val plain = config("trojan-go", "password" to "p").first("proxies")
        assertFalse(plain.has("ws-opts"))
        assertFalse(plain.has("ss-opts"))
        assertFalse(plain.getBoolean("skip-cert-verify"))
        val full = config("trojan-go", "network" to "ws", "reqHost" to "h.example.com", "ssMethod" to "aes-128-gcm", "ssPassword" to "x").first("proxies")
        assertEquals("h.example.com", full.getJSONObject("ws-opts").getJSONObject("headers").getString("Host"))
        assertEquals("aes-128-gcm", full.getJSONObject("ss-opts").getString("method"))
    }

    @Test
    fun `NaiveProxy credentials are escaped in the proxy address`() {
        val c = config("naive", "user" to "a@b", "password" to "p :/")
        assertEquals("https://a%40b:p%20%3A%2F@203.0.113.5:443", c.getString("proxy"))
        assertEquals("socks://127.0.0.1:${HelperEngines.HELPER_PORT}", c.getString("listen"))
    }

    @Test
    fun `an imported sing-box config cannot open its own listeners`() {
        val text =
            """{"inbounds":[{"type":"mixed","listen":"0.0.0.0","listen_port":1}],"experimental":{"clash_api":{}},
               "route":{"auto_detect_interface":true},"outbounds":[{"type":"direct","tag":"d"}]}"""
        assertEquals("singbox", HelperEngines.kindFor("custom", mapOf("json" to text)))
        val c = config("custom", "json" to text)
        assertEquals(1, c.getJSONArray("inbounds").length())
        assertEquals("127.0.0.1", c.first("inbounds").getString("listen"))
        assertFalse(c.has("experimental"))
        assertFalse(c.getJSONObject("route").has("auto_detect_interface"))
    }

    @Test
    fun `an imported Xray config keeps its outbounds and gets our inbounds`() {
        val text = """{"api":{"tag":"api"},"inbounds":[{"listen":"0.0.0.0","port":1}],"outbounds":[{"protocol":"freedom","tag":"mine"}]}"""
        assertNull(HelperEngines.kindFor("custom", mapOf("json" to text)))
        val c = JSONObject(XrayConfigBuilder.build("custom", mapOf("json" to text), 10808, 10809, JSONObject()))
        assertEquals("mine", c.first("outbounds").getString("tag"))
        assertEquals(10808, c.first("inbounds").getInt("port"))
        assertFalse(c.has("api"))
    }

    @Test
    fun `listeners cannot hide behind another letter case or an endpoint`() {
        val xray = """{"Metrics":{"listen":"0.0.0.0:1"},"API":{"listen":"0.0.0.0:2"},"inbounds":[],"Inbounds":[{"port":3}],"outbounds":[{"protocol":"freedom"}]}"""
        val x = JSONObject(XrayConfigBuilder.build("custom", mapOf("json" to xray), 10808, 10809, JSONObject()))
        assertEquals(setOf("log", "inbounds", "outbounds"), x.keys().asSequence().toSet())
        val sing = """{"Inbounds":[{"listen_port":3}],"Endpoints":[{"type":"wireguard","Listen_Port":4}],"outbounds":[{"type":"direct"}]}"""
        val c = config("custom", "json" to sing)
        assertFalse(c.has("Inbounds"))
        assertFalse(c.getJSONArray("Endpoints").getJSONObject(0).has("Listen_Port"))
    }

    @Test
    fun `the global mux switch leaves custom outbounds alone`() {
        val opt = JSONObject("""{"mux":{"enabled":true}}""")
        val text = """{"protocol":"vless","settings":{"address":"h","port":1,"id":"u","flow":"xtls-rprx-vision"}}"""
        val c = JSONObject(XrayConfigBuilder.build("custom", mapOf("json" to text), 1, 2, opt))
        assertFalse(c.first("outbounds").has("mux"))
    }

    @Test
    fun `a single Xray outbound gets the normal routing`() {
        val text = """{"protocol":"freedom","tag":"x"}"""
        val c = JSONObject(XrayConfigBuilder.build("custom", mapOf("json" to text), 10808, 10809, JSONObject()))
        assertEquals("proxy", c.first("outbounds").getString("tag"))
        assertTrue(c.has("routing"))
    }

    @Test(expected = IllegalArgumentException::class)
    fun `broken custom JSON is reported`() {
        XrayConfigBuilder.build("custom", mapOf("json" to "{"), 1, 2, JSONObject())
    }
}
