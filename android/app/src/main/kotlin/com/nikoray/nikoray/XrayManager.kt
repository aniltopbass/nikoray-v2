package com.nikoray.nikoray

import android.util.Log
import java.lang.reflect.InvocationTargetException
import java.lang.reflect.Proxy

/**
 * Runs Xray-core through libv2ray.aar (2dust/AndroidLibXrayLite).
 *
 * The AAR's gomobile API has changed between releases (e.g. startLoop gained a tunFd
 * parameter), so it is called through reflection: any recent AAR works without code
 * changes, and the app still builds in stub mode when the AAR is absent.
 */
object XrayManager {
    private const val TAG = "NikoXray"

    @Volatile private var controller: Any? = null

    @Volatile private var running = false

    /** Receives core log lines (forwarded to the Flutter log screen). */
    var onLog: ((String) -> Unit)? = null

    fun isLibraryPresent(): Boolean =
        try {
            Class.forName("libv2ray.Libv2ray")
            true
        } catch (_: ClassNotFoundException) {
            false
        }

    /** Optional one-time environment setup available in newer AARs. */
    fun initEnv(assetDir: String) {
        if (!isLibraryPresent()) return
        try {
            val lib = Class.forName("libv2ray.Libv2ray")
            val init = lib.methods.firstOrNull { it.name == "initCoreEnv" } ?: return
            when (init.parameterTypes.size) {
                2 -> init.invoke(null, assetDir, "")
                1 -> init.invoke(null, assetDir)
            }
        } catch (e: Exception) {
            Log.w(TAG, "initCoreEnv skipped: ${unwrap(e)}")
        }
    }

    /** Starts the core. Returns null on success or an error message. */
    fun start(jsonConfig: String): String? {
        if (running) stop()
        if (!isLibraryPresent()) {
            Log.w(TAG, "libv2ray not present — stub mode")
            running = true
            return null
        }
        return try {
            val lib = Class.forName("libv2ray.Libv2ray")
            val handlerClass = Class.forName("libv2ray.CoreCallbackHandler")
            val handler =
                Proxy.newProxyInstance(handlerClass.classLoader, arrayOf(handlerClass)) { _, method, args ->
                    if (method.name == "onEmitStatus") {
                        val msg = args?.lastOrNull()?.toString().orEmpty()
                        if (msg.isNotBlank()) {
                            Log.d(TAG, msg)
                            onLog?.invoke(msg)
                        }
                    }
                    when (method.returnType) {
                        java.lang.Long.TYPE -> 0L
                        Integer.TYPE -> 0
                        java.lang.Boolean.TYPE -> false
                        else -> null
                    }
                }
            val factory =
                lib.methods.first { it.name == "newCoreController" && it.parameterTypes.size == 1 }
            val ctrl = factory.invoke(null, handler) ?: return "Xray denetleyicisi oluşturulamadı"
            val startLoop = ctrl.javaClass.methods.first { it.name == "startLoop" }
            when (startLoop.parameterTypes.size) {
                1 -> startLoop.invoke(ctrl, jsonConfig)
                2 -> startLoop.invoke(ctrl, jsonConfig, 0)
                else -> return "Desteklenmeyen libv2ray sürümü"
            }
            controller = ctrl
            running = true
            Log.i(TAG, "Xray-core started")
            null
        } catch (e: Exception) {
            val msg = unwrap(e)
            Log.e(TAG, "Xray start failed: $msg")
            msg
        }
    }

    fun stop() {
        val ctrl = controller
        controller = null
        if (ctrl != null) {
            try {
                ctrl.javaClass.getMethod("stopLoop").invoke(ctrl)
            } catch (e: Exception) {
                Log.e(TAG, "Xray stop error: ${unwrap(e)}")
            }
        }
        running = false
    }

    fun isRunning() = running

    /** Real delay (ms) of a profile without connecting (libv2ray measureOutboundDelay), -1 on failure. */
    fun measureDelay(
        testConfig: String,
        url: String,
    ): Long {
        if (!isLibraryPresent()) return -1
        return try {
            val lib = Class.forName("libv2ray.Libv2ray")
            val m = lib.methods.firstOrNull { it.name == "measureOutboundDelay" && it.parameterTypes.size == 2 } ?: return -1
            (m.invoke(null, testConfig, url) as? Number)?.toLong() ?: -1
        } catch (e: Exception) {
            Log.d(TAG, "measureDelay failed: ${unwrap(e)}")
            -1
        }
    }

    private fun unwrap(e: Throwable): String {
        var t: Throwable = e
        while (t is InvocationTargetException && t.cause != null) t = t.cause!!
        return t.message ?: t.javaClass.simpleName
    }
}
