package com.nikoray.nikoray

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import kotlinx.coroutines.*
import org.json.JSONObject
import java.net.InetAddress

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
        private const val EVENT_CHANNEL  = "com.nikoray/vpn_events"
        private const val TAG = "NikoVpnPlugin"
        private var pendingConfig: String? = null
    }

    // ── FlutterPlugin ────────────────────────────────────────────────────────

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        methodChannel.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL)
        eventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                eventSink = events
            }
            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })
        registerServiceCallbacks()
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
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

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "connect" -> {
                val config = call.argument<String>("config") ?: "{}"
                connect(config, result)
            }
            "disconnect" -> {
                disconnect(result)
            }
            "getStatus" -> {
                val running = NikoVpnService.instance != null &&
                        Tun2SocksManager.isRunning()
                result.success(if (running) "connected" else "disconnected")
            }
            "ping" -> {
                val host = call.argument<String>("host") ?: "8.8.8.8"
                scope.launch {
                    val ms = measurePing(host)
                    withContext(Dispatchers.Main) { result.success(ms) }
                }
            }
            else -> result.notImplemented()
        }
    }

    // ── ActivityResult (VPN permission dialog) ───────────────────────────────

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == VPN_PREPARE_REQUEST) {
            if (resultCode == Activity.RESULT_OK) {
                pendingConfig?.let { startVpnService(it) }
            } else {
                // Send as a success event (map), not error() — error() kills the event stream
                eventSink?.success(mapOf("event" to "error", "message" to "Kullanıcı VPN iznini reddetti"))
            }
            pendingConfig = null
            return true
        }
        return false
    }

    // ── Connect / Disconnect ─────────────────────────────────────────────────

    private fun connect(config: String, result: MethodChannel.Result) {
        // Request VPN permission if needed
        val prepareIntent = VpnService.prepare(context)
        if (prepareIntent != null) {
            pendingConfig = config
            activity?.startActivityForResult(prepareIntent, VPN_PREPARE_REQUEST)
                ?: run {
                    result.error("NO_ACTIVITY", "Activity bulunamadı", null)
                    return
                }
        } else {
            startVpnService(config)
        }
        result.success(null)
    }

    private fun startVpnService(config: String) {
        val intent = Intent(context, NikoVpnService::class.java).apply {
            action = NikoVpnService.ACTION_START
            putExtra(NikoVpnService.EXTRA_CONFIG, config)
        }
        context.startForegroundService(intent)
        // Stats loop starts AFTER connected event — not here
        Log.i(TAG, "VPN service start requested")
    }

    private fun disconnect(result: MethodChannel.Result) {
        stopStatsLoop()
        val intent = Intent(context, NikoVpnService::class.java).apply {
            action = NikoVpnService.ACTION_STOP
        }
        context.startService(intent)
        result.success(null)
    }

    // ── Stats Loop ───────────────────────────────────────────────────────────

    private fun startStatsLoop() {
        statsJob?.cancel()
        var prevRx = 0L; var prevTx = 0L
        statsJob = scope.launch {
            while (isActive) {
                delay(2000)
                // Stop loop if VPN service died
                if (NikoVpnService.instance == null) break

                // TProxyGetStats() returns [tx_packets, tx_bytes, rx_packets, rx_bytes]
                val rawStats = Tun2SocksManager.getStats()
                val tx = rawStats?.getOrNull(1) ?: 0L
                val rx = rawStats?.getOrNull(3) ?: 0L
                val dlKbs = ((rx - prevRx).coerceAtLeast(0) / 2).toDouble()
                val ulKbs = ((tx - prevTx).coerceAtLeast(0) / 2).toDouble()
                prevRx = rx; prevTx = tx

                val ping = measurePing("8.8.8.8")
                withContext(Dispatchers.Main) {
                    eventSink?.success(mapOf(
                        "downloadSpeed" to dlKbs,
                        "uploadSpeed"   to ulKbs,
                        "ping"          to ping
                    ))
                }
            }
        }
    }

    private fun stopStatsLoop() {
        statsJob?.cancel()
        statsJob = null
    }

    // ── Callbacks from NikoVpnService ────────────────────────────────────────

    private fun registerServiceCallbacks() {
        NikoVpnService.onConnected = {
            scope.launch(Dispatchers.Main) {
                eventSink?.success(mapOf("event" to "connected"))
                startStatsLoop()   // start AFTER tunnel is confirmed up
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
                // Send as success event (map) not error() — error() kills the Dart stream
                eventSink?.success(mapOf("event" to "error", "message" to msg))
            }
        }
    }

    // ── Ping ─────────────────────────────────────────────────────────────────

    private suspend fun measurePing(host: String): Long = withContext(Dispatchers.IO) {
        try {
            val start = System.currentTimeMillis()
            val reachable = InetAddress.getByName(host).isReachable(3000)
            if (reachable) System.currentTimeMillis() - start else -1L
        } catch (_: Exception) { -1L }
    }
}
