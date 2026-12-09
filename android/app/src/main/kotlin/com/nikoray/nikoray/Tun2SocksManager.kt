package com.nikoray.nikoray

import android.util.Log
import hev.htproxy.TProxyService
import java.io.File

object Tun2SocksManager {
    private const val TAG = "NikoTun2Socks"
    private var thread: Thread? = null
    private var running = false
    private var proxy: TProxyService? = null

    private val libLoaded by lazy {
        try {
            TProxyService() // triggers System.loadLibrary("tun2socks") in companion init
            true
        } catch (e: UnsatisfiedLinkError) {
            Log.w(TAG, "libtun2socks.so not found — stub mode: ${e.message}")
            false
        }
    }

    fun start(
        tunFd: Int,
        socksPort: Int,
        cacheDir: File,
        mtu: Int = 1500,
    ): Boolean {
        if (running) stop()
        val configFile = writeConfig(socksPort, cacheDir, mtu)

        if (!libLoaded) {
            Log.w(TAG, "tun2socks stub mode — no packet forwarding")
            running = true
            return true
        }

        val svc = TProxyService()
        proxy = svc
        running = true

        // TProxyStartService blocks until TProxyStopService() is called, run on dedicated thread
        thread =
            Thread({
                try {
                    svc.TProxyStartService(configFile.absolutePath, tunFd)
                } catch (e: Exception) {
                    Log.e(TAG, "tun2socks crash: ${e.message}")
                } finally {
                    running = false
                }
            }, "tun2socks").apply {
                isDaemon = true
                start()
            }

        Log.i(TAG, "tun2socks started, TUN fd=$tunFd, SOCKS5 127.0.0.1:$socksPort")
        return true
    }

    fun stop() {
        running = false
        try {
            proxy?.TProxyStopService()
        } catch (_: Exception) {
        }
        thread?.join(2000)
        thread = null
        proxy = null
        Log.i(TAG, "tun2socks stopped")
    }

    fun getStats(): LongArray? =
        try {
            proxy?.TProxyGetStats()
        } catch (_: Exception) {
            null
        }

    fun isRunning() = running

    private fun writeConfig(
        socksPort: Int,
        cacheDir: File,
        mtu: Int,
    ): File {
        val yaml =
            """
tunnel:
  name: tun0
  mtu: $mtu
  multi-queue: false
socks5:
  port: $socksPort
  address: '127.0.0.1'
  udp: 'udp'
misc:
  task-stack-size: 81920
  connect-timeout: 5000
  read-write-timeout: 60000
  log-file: stderr
  log-level: warn
            """.trimIndent()
        val file = File(cacheDir, "tun2socks.yml")
        file.writeText(yaml)
        return file
    }
}
