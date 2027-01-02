package com.nikoray.nikoray

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Test

class XrayCompatTest {
    private fun outbound(
        protocol: String,
        vararg settings: Pair<String, Any?>,
        pin: String? = "ab12",
    ): JSONObject {
        val s = mapOf("host" to "203.0.113.5", "port" to 443) + settings
        return first(XrayConfigBuilder.build(protocol, s, 10808, 10809, JSONObject()) { _, _, _ -> pin })
    }

    private fun first(config: String) = JSONObject(config).getJSONArray("outbounds").getJSONObject(0)

    @Test
    fun `servers and users become flat settings`() {
        val vless = outbound("vless", "uuid" to "u", "flow" to "xtls-rprx-vision").getJSONObject("settings")
        assertFalse(vless.has("vnext"))
        assertEquals("203.0.113.5", vless.getString("address"))
        assertEquals(443, vless.getInt("port"))
        assertEquals("u", vless.getString("id"))
        assertEquals("xtls-rprx-vision", vless.getString("flow"))

        val socks = outbound("socks", "user" to "a", "password" to "b").getJSONObject("settings")
        assertFalse(socks.has("servers"))
        assertFalse(socks.has("users"))
        assertEquals("a", socks.getString("user"))
        assertEquals("b", socks.getString("pass"))
    }

    @Test
    fun `old custom configs are converted too`() {
        val text = """{"outbounds":[{"protocol":"trojan","settings":{"servers":[{"address":"h","port":1,"password":"p"}]}}]}"""
        val s = first(XrayConfigBuilder.build("custom", mapOf("json" to text), 1, 2, JSONObject())).getJSONObject("settings")
        assertEquals("p", s.getString("password"))
        assertFalse(s.has("servers"))
    }

    @Test
    fun `allowInsecure pins the certificate the server shows`() {
        val tls = outbound("trojan", "password" to "p", "allowInsecure" to true).getJSONObject("streamSettings").getJSONObject("tlsSettings")
        assertFalse(tls.has("allowInsecure"))
        assertEquals("ab12", tls.getString("pinnedPeerCertSha256"))
    }

    @Test
    fun `without allowInsecure or without an answer the certificate is verified normally`() {
        for (o in listOf(outbound("trojan", "password" to "p"), outbound("trojan", "password" to "p", "allowInsecure" to true, pin = null))) {
            val tls = o.getJSONObject("streamSettings").getJSONObject("tlsSettings")
            assertFalse(tls.has("allowInsecure"))
            assertFalse(tls.has("pinnedPeerCertSha256"))
        }
    }

    @Test
    fun `a chained server is never contacted directly`() {
        val s = mapOf("host" to "203.0.113.5", "port" to 443, "password" to "p", "allowInsecure" to true)
        val chain = JSONObject("""{"chain":{"protocol":"trojan","host":"203.0.113.9","port":443,"settings":{"password":"f","allowInsecure":true}}}""")
        val asked = mutableListOf<String>()
        XrayConfigBuilder.build("trojan", s, 1, 2, chain) { host, _, _ -> asked.add(host).let { "ab" } }
        assertEquals(listOf("203.0.113.9"), asked)
    }

    @Test
    fun `mKCP header and seed move to finalmask`() {
        val st = outbound("vless", "uuid" to "u", "network" to "kcp", "headerType" to "wechat-video", "seed" to "s").getJSONObject("streamSettings")
        assertFalse(st.getJSONObject("kcpSettings").has("seed"))
        assertFalse(st.getJSONObject("kcpSettings").has("header"))
        val udp = st.getJSONObject("finalmask").getJSONArray("udp")
        assertEquals("wechat", udp.getJSONObject(1).getJSONObject("settings").getString("header"))
        assertEquals("s", udp.getJSONObject(0).getJSONObject("settings").getString("value"))
    }

    @Test
    fun `the removed HTTP2 transport is reported`() {
        assertThrows(IllegalArgumentException::class.java) { outbound("vless", "uuid" to "u", "network" to "h2") }
    }
}
