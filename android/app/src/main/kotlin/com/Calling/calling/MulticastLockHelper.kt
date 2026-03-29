package com.Calling.calling

import android.content.Context
import android.net.wifi.WifiManager

class MulticastLockHelper(private val context: Context) {
    private var multicastLock: WifiManager.MulticastLock? = null

    fun acquire(): Boolean {
        return try {
            if (multicastLock == null) {
                val wifiManager = context.applicationContext
                    .getSystemService(Context.WIFI_SERVICE) as? WifiManager
                    ?: return false

                multicastLock = wifiManager.createMulticastLock("local_call_app_lock").apply {
                    setReferenceCounted(true)
                }
            }

            if (multicastLock?.isHeld != true) {
                multicastLock?.acquire()
            }

            true
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    fun release() {
        try {
            if (multicastLock?.isHeld == true) {
                multicastLock?.release()
            }
        } catch (_: Exception) {
            // Ignore lock release failures on device-specific stacks.
        } finally {
            multicastLock = null
        }
    }
}
