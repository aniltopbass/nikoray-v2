package com.nikoray.nikoray

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONObject

class NikoVpnService : VpnService() {
    companion object {
        const val ACTION_START = "com.nikoray.nikoray.START_VPN"
        const val ACTION_STOP = "com.nikoray.nikoray.STOP_VPN"
        const val EXTRA_CONFIG = "vpn_config"
        const val NOTIFICATION_ID = 1001
        const val CHANNEL_ID = "nikoray_vpn"
        const val SOCKS5_PORT = 10808 // Local SOCKS5 port Xray listens on

        var instance: NikoVpnService? = null
            private set

        // Callbacks invoked on the UI thread by NikoVpnPlugin
        var onConnected: (() -> Unit)? = null
        var onDisconnected: (() -> Unit)? = null
        var onError: ((String) -> Unit)? = null
    }

    private var tunInterface: ParcelFileDescriptor? = null
    private var configJson: String = ""
    private var protocol: String = "direct"
    private var settings: Map<String, Any> = emptyMap()

    // ── Lifecycle ────────────────────────────────────────────────────────────

    override fun onCreate() {
        super.onCreate()
        instance = this
        createNotificationChannel()
        // Wire VpnService.protect() to XrayManager so outbound sockets bypass the tunnel
        XrayManager.protectFd = { fd -> protect(fd) }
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
                startForeground(NOTIFICATION_ID, buildNotification("Bağlanıyor..."))
                Thread({ startVpn() }, "nikovpn-start").start()
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        XrayManager.protectFd = null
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
            // 1. Start Xray-core with the selected protocol config
            val xrayConfig = XrayManager.buildConfig(protocol, settings, SOCKS5_PORT)
            val xrayOk = XrayManager.start(xrayConfig, SOCKS5_PORT)
            if (!xrayOk) throw Exception("Xray-core başlatılamadı")

            // 2. Wait briefly for Xray to open the SOCKS5 port
            Thread.sleep(300)

            // 3. Build TUN interface
            val builder =
                Builder()
                    .setSession("Nikoray")
                    .setMtu(8500)
                    .addAddress("10.0.0.2", 24)
                    .addRoute("0.0.0.0", 0) // Route all IPv4
                    // No ::/0 route: the proxy server has no IPv6 egress, so v6 connections
                    // would "connect" locally then die. Without a v6 route Android blocks v6
                    // for this VPN and apps fall back to IPv4 immediately.
                    .addDnsServer("8.8.8.8")
                    .addDnsServer("1.1.1.1")

            // Exclude our own app from the tunnel (avoids routing loops)
            builder.addDisallowedApplication(packageName)

            tunInterface = builder.establish()
                ?: throw Exception("TUN arayüzü oluşturulamadı")

            val tunFd = tunInterface!!.fd

            // 4. Xray outbound sockets are protected via XrayManager.protectFd (wired in onCreate).
            //    tun2socks connects to 127.0.0.1 (loopback) — no protect() needed there.

            // 5. Start tun2socks: reads from TUN fd, forwards to Xray SOCKS5
            val t2sOk = Tun2SocksManager.start(tunFd, SOCKS5_PORT, cacheDir)
            if (!t2sOk) throw Exception("tun2socks başlatılamadı")

            // 6. Update notification and notify Flutter
            startForeground(NOTIFICATION_ID, buildNotification("Bağlı"))
            onConnected?.invoke()
            Log.i("NikoVPN", "VPN tunnel up — protocol=$protocol, SOCKS5=127.0.0.1:$SOCKS5_PORT")
        } catch (e: Exception) {
            Log.e("NikoVPN", "startVpn error: ${e.message}", e)
            onError?.invoke(e.message ?: "Bilinmeyen hata")
            stopVpn()
        }
    }

    // ── VPN Stop ─────────────────────────────────────────────────────────────

    fun stopVpn() {
        try {
            Tun2SocksManager.stop()
            XrayManager.stop()
            tunInterface?.close()
            tunInterface = null
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            onDisconnected?.invoke()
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
            val map = mutableMapOf<String, Any>()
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
