package com.nikoray.nikoray

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.VpnService
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log

/** Last profile + options and small flags needed while the Flutter UI is not running. */
object NativePrefs {
    private const val FILE = "nikoray_native"

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun saveLast(
        ctx: Context,
        config: String,
        options: String,
    ) = prefs(ctx).edit().putString("config", config).putString("options", options).apply()

    fun lastConfig(ctx: Context) = prefs(ctx).getString("config", null)

    fun lastOptions(ctx: Context) = prefs(ctx).getString("options", "{}") ?: "{}"

    fun setConnectOnBoot(
        ctx: Context,
        v: Boolean,
    ) = prefs(ctx).edit().putBoolean("connectOnBoot", v).apply()

    fun connectOnBoot(ctx: Context) = prefs(ctx).getBoolean("connectOnBoot", false)

    /** Starts the VPN with the last profile. Returns false when permission or a profile is missing. */
    fun startLast(ctx: Context): Boolean {
        val config = lastConfig(ctx) ?: return false
        if (VpnService.prepare(ctx) != null) return false
        val intent =
            Intent(ctx, NikoVpnService::class.java).apply {
                action = NikoVpnService.ACTION_START
                putExtra(NikoVpnService.EXTRA_CONFIG, config)
                putExtra(NikoVpnService.EXTRA_OPTIONS, lastOptions(ctx))
            }
        ctx.startForegroundService(intent)
        return true
    }

    fun refreshTile(ctx: Context) {
        try {
            TileService.requestListeningState(ctx, ComponentName(ctx, NikoTileService::class.java))
        } catch (_: Exception) {
        }
    }
}

/** Quick-settings tile: one tap connects / disconnects the last profile. */
class NikoTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        update()
    }

    private fun running() = NikoVpnService.instance != null && Tun2SocksManager.isRunning()

    private fun update() {
        val tile = qsTile ?: return
        val on = running()
        tile.state = if (on) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.label = "NikoRay"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) tile.subtitle = if (on) "Bağlı" else "Bağlı değil"
        tile.icon = Icon.createWithResource(this, android.R.drawable.ic_lock_lock)
        tile.updateTile()
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    override fun onClick() {
        super.onClick()
        if (running()) {
            startService(Intent(this, NikoVpnService::class.java).apply { action = NikoVpnService.ACTION_STOP })
        } else if (!NativePrefs.startLast(this)) {
            // No permission yet or no profile: open the app.
            val open = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (Build.VERSION.SDK_INT >= 34) {
                val pi = PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE)
                startActivityAndCollapse(pi)
            } else {
                @Suppress("DEPRECATION")
                startActivityAndCollapse(open)
            }
        }
        qsTile?.let {
            it.state = Tile.STATE_UNAVAILABLE
            it.updateTile()
        }
    }
}

/** Reconnects after reboot when "Açılışta otomatik bağlan" is on. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        if (!NativePrefs.connectOnBoot(context)) return
        val ok = NativePrefs.startLast(context)
        Log.i("NikoBoot", "connect on boot: ${if (ok) "started" else "skipped"}")
    }
}
