package com.nikoray.nikoray

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.net.InetSocketAddress
import java.net.Socket

class NikoVpnService : VpnService() {
    companion object {
        const val ACTION_START = "com.nikoray.nikoray.START_VPN"
        const val ACTION_STOP = "com.nikoray.nikoray.STOP_VPN"
        const val EXTRA_CONFIG = "vpn_config"
        const val EXTRA_OPTIONS = "vpn_options"
        const val NOTIFICATION_ID = 1001
        const val CHANNEL_ID = "nikoray_vpn"
        const val SOCKS5_PORT = 10808 // Local SOCKS5 port Xray listens on (tun2socks → Xray)
        const val HTTP_PORT = 10809 // Local HTTP proxy (URL test, speed test, "via tunnel" tools)

        var instance: NikoVpnService? = null
            private set

        // Callbacks invoked on the UI thread by NikoVpnPlugin
        var onConnected: (() -> Unit)? = null
        var onDisconnected: (() -> Unit)? = null
        var onError: ((String) -> Unit)? = null

        fun geoAvailable(ctx: android.content.Context) =
            java.io.File(ctx.filesDir, "geoip.dat").exists() && java.io.File(ctx.filesDir, "geosite.dat").exists()
    }

    private var tunInterface: ParcelFileDescriptor? = null
    private var configJson: String = ""
    private var protocol: String = "direct"
    private var settings: Map<String, Any?> = emptyMap()
    private var options: JSONObject = JSONObject()
    private var profileName: String = ""

    // ── Lifecycle ────────────────────────────────────────────────────────────

    override fun onCreate() {
        super.onCreate()
        instance = this
        createNotificationChannel()
        Log.i("NikoVPN", "Service created")
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int,
    ): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopVpn()
                return START_NOT_STICKY
            }

            ACTION_START -> {
                val rawConfig = intent.getStringExtra(EXTRA_CONFIG) ?: ""
                parseConfig(rawConfig)
                options =
                    try {
                        JSONObject(intent.getStringExtra(EXTRA_OPTIONS) ?: "{}")
                    } catch (_: Exception) {
                        JSONObject()
                    }
                options.put("geoAvailable", geoAvailable(this))
                startForeground(NOTIFICATION_ID, buildNotification("Bağlanıyor..."))
                Thread({ startVpn() }, "nikovpn-start").start()
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        instance = null
        stopVpn()
        super.onDestroy()
        Log.i("NikoVPN", "Service destroyed")
    }

    override fun onRevoke() {
        stopVpn()
        super.onRevoke()
    }

    // ── VPN Start ────────────────────────────────────────────────────────────

    private fun startVpn() {
        try {
            // 1. Protocols Xray cannot speak run in a helper engine (see HelperEngines.kindFor)
            //    that exposes SOCKS5; Xray chains to it so routing, DNS and hotspot still apply.
            var xrayProtocol = protocol
            var xraySettings: Map<String, Any?> = settings
            var xrayOptions = options
            // SSH through another profile (NetMod "tunneling over VPN"): Xray must be up first,
            // exposing the front profile on CHAIN_PORT for the SSH engine to dial through.
            var chainedHelper = false
            if (HelperEngines.kindFor(protocol, settings) != null) {
                HelperEngines.onExit = { msg ->
                    Log.e("NikoVPN", "helper exited: $msg")
                    onError?.invoke(msg)
                    stopVpn()
                }
                chainedHelper = protocol == "ssh" && options.optJSONObject("chain") != null
                if (!chainedHelper) {
                    HelperEngines.start(this, protocol, settings, options)?.let { throw Exception(it) }
                }
                xrayProtocol = "socks"
                xraySettings = mapOf("host" to "127.0.0.1", "port" to HelperEngines.HELPER_PORT)
                xrayOptions = JSONObject(options.toString())
                if (chainedHelper) {
                    xrayOptions.optJSONObject("chain")?.put("inboundPort", HelperEngines.CHAIN_PORT)
                } else {
                    xrayOptions.remove("chain")
                }
                xrayOptions.optJSONObject("fragment")?.put("enabled", false)
                xrayOptions.optJSONObject("noise")?.put("enabled", false)
                xrayOptions.remove("balance")
                xrayOptions.optJSONObject("mux")?.put("enabled", false)
            }
            if (HelperEngines.needsTcpDns(protocol)) {
                // DNS over TCP: works through SSH even without udpgw, and through HTTP and NaiveProxy.
                xrayOptions = JSONObject(xrayOptions.toString())
                val dns = xrayOptions.optJSONArray("remoteDns")
                if (dns != null) {
                    for (i in 0 until dns.length()) {
                        val d = dns.optString(i)
                        if (Regex("""^\d+\.\d+\.\d+\.\d+$""").matches(d)) dns.put(i, "tcp://$d")
                    }
                }
            }

            // 2. Start Xray-core with the selected profile + user options
            val xrayConfig = XrayConfigBuilder.build(xrayProtocol, xraySettings, SOCKS5_PORT, HTTP_PORT, xrayOptions)
            XrayManager.initEnv(filesDir.absolutePath)
            XrayManager.start(xrayConfig)?.let { throw Exception("Xray-core başlatılamadı: $it") }

            // 2. Wait until Xray has opened its SOCKS5 port (max 3 s)
            waitForPort(SOCKS5_PORT, 3000)

            if (chainedHelper) {
                waitForPort(HelperEngines.CHAIN_PORT, 3000)
                val helperOptions = JSONObject(options.toString()).put("upstream", "127.0.0.1:${HelperEngines.CHAIN_PORT}")
                HelperEngines.start(this, protocol, settings, helperOptions)?.let { throw Exception(it) }
            }

            // 3. Build the TUN interface
            val mtu = options.optInt("mtu", 1500).coerceIn(1280, 9000)
            val builder =
                Builder()
                    .setSession(profileName.ifEmpty { "NikoRay" })
                    .setMtu(mtu)
                    .addAddress("10.0.0.2", 24)
                    .addRoute("0.0.0.0", 0)
            if (options.optBoolean("ipv6")) {
                builder.addAddress("fd66:6e6b:7279::2", 126).addRoute("::", 0)
            }
            // Without a v6 route Android blocks v6 for this VPN and apps fall back to IPv4.

            val dnsList = options.optJSONArray("tunDns")
            var dnsAdded = 0
            if (dnsList != null) {
                for (i in 0 until dnsList.length()) {
                    try {
                        builder.addDnsServer(dnsList.getString(i).trim())
                        dnsAdded++
                    } catch (e: Exception) {
                        Log.w("NikoVPN", "Invalid DNS ignored: ${dnsList.optString(i)}")
                    }
                }
            }
            if (dnsAdded == 0) builder.addDnsServer("1.1.1.1").addDnsServer("8.8.8.8")

            // 4. Per-app filter. Our own app always bypasses the tunnel (no routing loop).
            applyAppFilter(builder)

            tunInterface = builder.establish()
                ?: throw Exception("TUN arayüzü oluşturulamadı")

            // 5. Start tun2socks: reads from TUN fd, forwards to Xray SOCKS5
            val t2sOk = Tun2SocksManager.start(tunInterface!!.fd, SOCKS5_PORT, cacheDir, mtu)
            if (!t2sOk) throw Exception("tun2socks başlatılamadı")

            // 6. Update notification and notify Flutter
            val nm = getSystemService(NotificationManager::class.java)
            nm.notify(NOTIFICATION_ID, buildNotification("Bağlı · ${profileName.ifEmpty { protocol.uppercase() }}"))
            onConnected?.invoke()
            NativePrefs.refreshTile(this)
            Log.i("NikoVPN", "VPN tunnel up — protocol=$protocol")
        } catch (e: Exception) {
            Log.e("NikoVPN", "startVpn error: ${e.message}", e)
            onError?.invoke(e.message ?: "Bilinmeyen hata")
            stopVpn()
        }
    }

    private fun applyAppFilter(builder: Builder) {
        val mode = options.optString("appMode", "all")
        val apps = options.optJSONArray("apps")
        val list = mutableListOf<String>()
        if (apps != null) for (i in 0 until apps.length()) list.add(apps.optString(i))
        when {
            mode == "allow" && list.isNotEmpty() -> {
                var added = 0
                for (pkg in list) {
                    if (pkg == packageName) continue
                    try {
                        builder.addAllowedApplication(pkg)
                        added++
                    } catch (_: PackageManager.NameNotFoundException) {
                    }
                }
                if (added == 0) builder.addDisallowedApplication(packageName)
            }
            mode == "bypass" -> {
                builder.addDisallowedApplication(packageName)
                for (pkg in list) {
                    if (pkg == packageName) continue
                    try {
                        builder.addDisallowedApplication(pkg)
                    } catch (_: PackageManager.NameNotFoundException) {
                    }
                }
            }
            else -> builder.addDisallowedApplication(packageName)
        }
    }

    private fun waitForPort(
        port: Int,
        timeoutMs: Long,
    ) {
        val deadline = System.currentTimeMillis() + timeoutMs
        while (System.currentTimeMillis() < deadline) {
            try {
                Socket().use { it.connect(InetSocketAddress("127.0.0.1", port), 200) }
                return
            } catch (_: Exception) {
                Thread.sleep(100)
            }
        }
        Log.w("NikoVPN", "Port $port did not open within ${timeoutMs}ms — continuing")
    }

    // ── VPN Stop ─────────────────────────────────────────────────────────────

    fun stopVpn() {
        try {
            HelperEngines.onExit = null
            HelperEngines.stop()
            Tun2SocksManager.stop()
            XrayManager.stop()
            tunInterface?.close()
            tunInterface = null
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            onDisconnected?.invoke()
            NativePrefs.refreshTile(this)
            Log.i("NikoVPN", "VPN tunnel down")
        } catch (e: Exception) {
            Log.e("NikoVPN", "stopVpn error: ${e.message}")
        }
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private fun parseConfig(raw: String) {
        if (raw.isEmpty()) return
        try {
            val j = JSONObject(raw)
            protocol = j.optString("protocol", "direct")
            profileName = j.optString("name", "")
            val map = mutableMapOf<String, Any?>()
            // host and port live at top-level — merge them first so outbound builders can use them
            map["host"] = j.optString("host", "")
            map["port"] = j.optInt("port", 443)
            val settingsObj = j.optJSONObject("settings")
            settingsObj?.keys()?.forEach { k -> map[k] = settingsObj.get(k) }
            settings = map
        } catch (e: Exception) {
            Log.e("NikoVPN", "Config parse error: ${e.message}")
        }
    }

    // ── Notification ─────────────────────────────────────────────────────────

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel =
                NotificationChannel(
                    CHANNEL_ID,
                    "Nikoray VPN",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply { description = "VPN bağlantı durumu" }
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }

    private fun buildNotification(status: String): Notification {
        val stopIntent =
            PendingIntent.getService(
                this,
                0,
                Intent(this, NikoVpnService::class.java).apply { action = ACTION_STOP },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val openIntent =
            PendingIntent.getActivity(
                this,
                0,
                Intent(this, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        return NotificationCompat
            .Builder(this, CHANNEL_ID)
            .setContentTitle("Nikoray")
            .setContentText(status)
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentIntent(openIntent)
            .addAction(android.R.drawable.ic_delete, "Kes", stopIntent)
            .setOngoing(true)
            .build()
    }
}
