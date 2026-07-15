package com.nikoray.nikoray

import android.util.Log
import java.io.File

/**
 * Wraps hev-socks5-tunnel (libtun2socks.so).
 * Source: https://github.com/heiher/hev-socks5-tunnel
 * Build: ndk-build or cmake with Android NDK, targeting arm64-v8a and armeabi-v7a.
 *
 * The library exposes two C functions via JNI:
 *   int hev_socks5_tunnel_main(int argc, char *argv[])   — blocking, runs tunnel loop
 *   void hev_socks5_tunnel_terminate()                    — stops the loop
 *
 * We run hev_socks5_tunnel_main on a dedicated thread.
 *
 * Config YAML written to cacheDir/tun2socks.yml:
 *   tunnel:
 *     name: tun0
 *     mtu: 8500
 *     multi-queue: false
 *   socks5:
 *     port: <socksPort>
 *     address: '127.0.0.1'
 *     udp: 'udp'
 *   misc:
 *     task-stack-size: 81920
 *     connect-timeout: 5000
 *     read-write-timeout: 60000
 *     log-file: stderr
 *     log-level: warn
 */
object Tun2SocksManager {
    private const val TAG = "NikoTun2Socks"
    private var thread: Thread? = null
    private var running = false
    private var tunFd: Int = -1

    // Native declarations — resolved from libtun2socks.so at runtime
    private external fun hevSocks5TunnelMain(argc: Int, argv: Array<String>): Int
    private external fun hevSocks5TunnelTerminate()
    private external fun hevSocks5TunnelSetTunFd(fd: Int)

    private val libLoaded by lazy {
        try {
            System.loadLibrary("tun2socks")
            true
        } catch (e: UnsatisfiedLinkError) {
            Log.w(TAG, "libtun2socks.so not found — stub mode: ${e.message}")
            false
        }
    }

    fun start(tunFd: Int, socksPort: Int, cacheDir: File): Boolean {
        if (running) stop()
        this.tunFd = tunFd
        val configFile = writeConfig(socksPort, cacheDir)

        if (!libLoaded) {
            Log.w(TAG, "tun2socks stub mode — no packet forwarding")
            running = true
            return true
        }

        running = true
        thread = Thread({
            try {
                hevSocks5TunnelSetTunFd(tunFd)
                val args = arrayOf("hev-socks5-tunnel", configFile.absolutePath)
                hevSocks5TunnelMain(args.size, args)
            } catch (e: Exception) {
                Log.e(TAG, "tun2socks crash: ${e.message}")
            } finally {
                running = false
            }
        }, "tun2socks").apply { isDaemon = true; start() }

        Log.i(TAG, "tun2socks started, TUN fd=$tunFd, SOCKS5 127.0.0.1:$socksPort")
        return true
    }

    fun stop() {
        running = false
        if (libLoaded) {
            try { hevSocks5TunnelTerminate() } catch (_: Exception) {}
        }
        thread?.interrupt()
        thread = null
        Log.i(TAG, "tun2socks stopped")
    }

    fun isRunning() = running

    private fun writeConfig(socksPort: Int, cacheDir: File): File {
        val yaml = """
tunnel:
  name: tun0
  mtu: 8500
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
