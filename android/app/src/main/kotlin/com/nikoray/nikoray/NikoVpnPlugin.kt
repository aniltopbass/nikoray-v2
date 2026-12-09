package com.nikoray.nikoray

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.VpnService
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import org.json.JSONObject
import java.security.MessageDigest

class NikoVpnPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.ActivityResultListener {
    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private lateinit var context: Context
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var eventSink: EventChannel.EventSink? = null
    private var statsJob: Job? = null
    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())

    companion object {
        const val VPN_PREPARE_REQUEST = 7001
        private const val METHOD_CHANNEL = "com.nikoray/vpn"
        private const val EVENT_CHANNEL = "com.nikoray/vpn_events"
        private const val TAG = "NikoVpnPlugin"
        private var pendingConfig: String? = null
        private var pendingOptions: String? = null
    }

    // ── FlutterPlugin ────────────────────────────────────────────────────────

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        methodChannel.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL)
        eventChannel.setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(
                    arguments: Any?,
                    events: EventChannel.EventSink,
                ) {
                    eventSink = events
                    // Service may already be running (app reopened while connected)
                    if (NikoVpnService.instance != null && Tun2SocksManager.isRunning()) startStatsLoop()
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            },
        )
        registerServiceCallbacks()
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        XrayManager.onLog = null
        scope.cancel()
    }

    // ── ActivityAware ────────────────────────────────────────────────────────

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeActivityResultListener(this)
        activity = null
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    // ── MethodCallHandler ────────────────────────────────────────────────────

    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            "connect" -> {
                val config = call.argument<String>("config") ?: "{}"
                val options = call.argument<String>("options") ?: "{}"
                connect(config, options, result)
            }
            "disconnect" -> disconnect(result)
            "getStatus" -> {
                val running = NikoVpnService.instance != null && Tun2SocksManager.isRunning()
                result.success(if (running) "connected" else "disconnected")
            }
            "getHwid" -> result.success(hwid())
            "setNativePrefs" -> {
                call.argument<Boolean>("connectOnBoot")?.let { NativePrefs.setConnectOnBoot(context, it) }
                result.success(null)
            }
            "measureDelay" -> {
                val config = call.argument<String>("config") ?: "{}"
                val options = call.argument<String>("options") ?: "{}"
                val url = call.argument<String>("url") ?: "https://www.gstatic.com/generate_204"
                scope.launch {
                    val ms =
                        try {
                            val j = JSONObject(config)
                            val map = mutableMapOf<String, Any?>("host" to j.optString("host"), "port" to j.optInt("port", 443))
                            j.optJSONObject("settings")?.let { st -> st.keys().forEach { k -> map[k] = st.get(k) } }
                            val opt = JSONObject(options).put("geoAvailable", NikoVpnService.geoAvailable(context))
                            XrayManager.initEnv(context.filesDir.absolutePath)
                            XrayManager.measureDelay(XrayConfigBuilder.buildForTest(j.optString("protocol"), map, opt), url)
                        } catch (e: Exception) {
                            Log.d(TAG, "measureDelay: ${e.message}")
                            -1L
                        }
                    withContext(Dispatchers.Main) { result.success(ms) }
                }
            }
            "getInstalledApps" ->
                scope.launch {
                    val apps =
                        try {
                            installedApps()
                        } catch (e: Exception) {
                            Log.e(TAG, "installedApps: ${e.message}")
                            emptyList()
                        }
                    withContext(Dispatchers.Main) { result.success(apps) }
                }
            "openVpnSettings" -> {
                openSettings(Settings.ACTION_VPN_SETTINGS)
                result.success(null)
            }
            "openBatterySettings" -> {
                openSettings(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    // ── ActivityResult (VPN permission dialog) ───────────────────────────────

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ): Boolean {
        if (requestCode != VPN_PREPARE_REQUEST) return false
        if (resultCode == Activity.RESULT_OK) {
            pendingConfig?.let { startVpnService(it, pendingOptions ?: "{}") }
        } else {
            // Sent as a data event, not error(): error() would end the Dart stream
            eventSink?.success(mapOf("event" to "error", "message" to "VPN izni verilmedi"))
        }
        pendingConfig = null
        pendingOptions = null
        return true
    }

    // ── Connect / Disconnect ─────────────────────────────────────────────────

    private fun connect(
        config: String,
        options: String,
        result: MethodChannel.Result,
    ) {
        val prepareIntent = VpnService.prepare(context)
        if (prepareIntent != null) {
            val act = activity
            if (act == null) {
                result.error("NO_ACTIVITY", "Activity bulunamadı", null)
                return
            }
            pendingConfig = config
            pendingOptions = options
            act.startActivityForResult(prepareIntent, VPN_PREPARE_REQUEST)
        } else {
            startVpnService(config, options)
        }
        result.success(null)
    }

    private fun startVpnService(
        config: String,
        options: String,
    ) {
        val intent =
            Intent(context, NikoVpnService::class.java).apply {
                action = NikoVpnService.ACTION_START
                putExtra(NikoVpnService.EXTRA_CONFIG, config)
                putExtra(NikoVpnService.EXTRA_OPTIONS, options)
            }
        context.startForegroundService(intent)
        NativePrefs.saveLast(context, config, options)
        Log.i(TAG, "VPN service start requested")
    }

    private fun disconnect(result: MethodChannel.Result) {
        stopStatsLoop()
        val intent = Intent(context, NikoVpnService::class.java).apply { action = NikoVpnService.ACTION_STOP }
        context.startService(intent)
        result.success(null)
    }

    // ── Stats ────────────────────────────────────────────────────────────────

    /** Emits bytes/second and byte totals every 2 s while the tunnel is up. */
    private fun startStatsLoop() {
        statsJob?.cancel()
        statsJob =
            scope.launch {
                // TProxyGetStats() returns [tx_packets, tx_bytes, rx_packets, rx_bytes]
                val first = Tun2SocksManager.getStats()
                val baseTx = first?.getOrNull(1) ?: 0L
                val baseRx = first?.getOrNull(3) ?: 0L
                var prevTx = baseTx
                var prevRx = baseRx
                while (isActive) {
                    delay(2000)
                    if (NikoVpnService.instance == null) break
                    val raw = Tun2SocksManager.getStats()
                    val tx = raw?.getOrNull(1) ?: prevTx
                    val rx = raw?.getOrNull(3) ?: prevRx
                    val down = (rx - prevRx).coerceAtLeast(0) / 2.0
                    val up = (tx - prevTx).coerceAtLeast(0) / 2.0
                    prevTx = tx
                    prevRx = rx
                    withContext(Dispatchers.Main) {
                        eventSink?.success(
                            mapOf(
                                "downloadSpeed" to down,
                                "uploadSpeed" to up,
                                "rxBytes" to (rx - baseRx).coerceAtLeast(0).toDouble(),
                                "txBytes" to (tx - baseTx).coerceAtLeast(0).toDouble(),
                            ),
                        )
                    }
                }
            }
    }

    private fun stopStatsLoop() {
        statsJob?.cancel()
        statsJob = null
    }

    // ── Callbacks from NikoVpnService / Xray ─────────────────────────────────

    private fun registerServiceCallbacks() {
        NikoVpnService.onConnected = {
            scope.launch(Dispatchers.Main) {
                eventSink?.success(mapOf("event" to "connected"))
                startStatsLoop()
            }
        }
        NikoVpnService.onDisconnected = {
            scope.launch(Dispatchers.Main) {
                stopStatsLoop()
                eventSink?.success(mapOf("event" to "disconnected"))
            }
        }
        NikoVpnService.onError = { msg ->
            scope.launch(Dispatchers.Main) {
                eventSink?.success(mapOf("event" to "error", "message" to msg))
            }
        }
        XrayManager.onLog = { line ->
            scope.launch(Dispatchers.Main) {
                eventSink?.success(mapOf("event" to "log", "message" to line))
            }
        }
        HelperEngines.onLog = { line ->
            scope.launch(Dispatchers.Main) {
                eventSink?.success(mapOf("event" to "log", "message" to line))
            }
        }
    }

    // ── Device helpers ───────────────────────────────────────────────────────

    @SuppressLint("HardwareIds")
    private fun hwid(): String {
        val id = Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"
        val md = MessageDigest.getInstance("MD5").digest("nikoray:$id".toByteArray())
        return md.joinToString("") { "%02x".format(it) }
    }

    private fun installedApps(): List<Map<String, Any?>> {
        val pm = context.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val packages =
            pm.queryIntentActivities(launcher, 0)
                .map { it.activityInfo.packageName }
                .filter { it != context.packageName }
                .toSortedSet()
        return packages.mapNotNull { pkg ->
            try {
                val info = pm.getApplicationInfo(pkg, 0)
                mapOf(
                    "package" to pkg,
                    "label" to pm.getApplicationLabel(info).toString(),
                    "system" to ((info.flags and ApplicationInfo.FLAG_SYSTEM) != 0),
                    "icon" to iconBytes(pm, info),
                )
            } catch (_: PackageManager.NameNotFoundException) {
                null
            }
        }
    }

    private fun iconBytes(
        pm: PackageManager,
        info: ApplicationInfo,
    ): ByteArray? =
        try {
            val d = pm.getApplicationIcon(info)
            val size = 72
            val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            d.setBounds(0, 0, size, size)
            d.draw(canvas)
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
            bmp.recycle()
            out.toByteArray()
        } catch (_: Exception) {
            null
        }

    private fun openSettings(action: String) {
        try {
            val i = Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            (activity ?: context).startActivity(i)
        } catch (e: Exception) {
            Log.w(TAG, "Cannot open $action: ${e.message}")
            try {
                context.startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } catch (_: Exception) {
            }
        }
    }
}
