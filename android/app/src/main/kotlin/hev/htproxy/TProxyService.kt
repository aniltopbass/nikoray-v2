package hev.htproxy

/**
 * JNI binding for hev-socks5-tunnel (libtun2socks.so).
 * The library's JNI_OnLoad registers native methods against this exact class via RegisterNatives.
 * Package and class name must match PKGNAME=hev/htproxy and CLSNAME=TProxyService in hev-jni.c.
 */
class TProxyService {
    companion object {
        init {
            System.loadLibrary("tun2socks")
        }
    }

    /** Start the tunnel loop in a background thread. Blocks until TProxyStopService() is called. */
    external fun TProxyStartService(configPath: String, fd: Int)

    /** Signal the tunnel loop to exit. */
    external fun TProxyStopService()

    /** Returns [tx_packets, tx_bytes, rx_packets, rx_bytes]. */
    external fun TProxyGetStats(): LongArray
}
