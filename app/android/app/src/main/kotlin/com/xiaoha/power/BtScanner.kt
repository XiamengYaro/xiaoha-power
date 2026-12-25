package com.xiaoha.power

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper

/**
 * Scans for battery broadcast name: ^HBB?<batteryNo>SOC\d+$
 * Uses BLE advertising scan first (modern low-power peripheral mode), plus classic discovery fallback.
 */
object BtScanner {
    @Volatile private var scanning = false

    @SuppressLint("MissingPermission")
    fun scanLevel(context: Context, batteryNo: String, timeoutMs: Long = 5000, callback: (Int?, String) -> Unit) {
        if (scanning) {
            callback(null, "正在扫描中")
            return
        }
        scanning = true
        val main = Handler(Looper.getMainLooper())
        val regex = Regex("^HBB?$batteryNo\\s*SOC\\s*(\\d+)$", RegexOption.IGNORE_CASE)
        var finished = false
        var bleScanner: BluetoothLeScanner? = null
        var bleCallback: ScanCallback? = null
        var classicReceiver: BroadcastReceiver? = null
        val adapter: BluetoothAdapter? = try {
            (context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        } catch (e: Exception) {
            null
        }

        fun finish(level: Int?, msg: String) {
            if (finished) return
            finished = true
            scanning = false
            try {
                val s = bleScanner
                val cb = bleCallback
                if (s != null && cb != null) s.stopScan(cb)
            } catch (_: Throwable) {
            }
            try {
                if (classicReceiver != null) context.unregisterReceiver(classicReceiver)
            } catch (_: Throwable) {
            }
            try {
                adapter?.cancelDiscovery()
            } catch (_: Throwable) {
            }
            main.post { callback(level, msg) }
        }

        if (adapter == null || !adapter.isEnabled) {
            finish(null, "蓝牙未开启")
            return
        }

        fun tryName(name: String?): Boolean {
            if (name.isNullOrEmpty()) return false
            val m = regex.find(name)
            if (m != null) {
                val lv = m.groupValues[1].toIntOrNull()
                if (lv != null && lv in 0..100) {
                    finish(lv, "蓝牙实时电量")
                    return true
                }
            }
            return false
        }

        main.postDelayed({ finish(null, "5秒内未搜索到电池蓝牙广播") }, timeoutMs)

        try {
            bleScanner = adapter.bluetoothLeScanner
            if (bleScanner != null) {
                bleCallback = object : ScanCallback() {
                    override fun onScanResult(callbackType: Int, result: ScanResult) {
                        try {
                            if (tryName(result.scanRecord?.deviceName)) return
                            tryName(result.device?.name)
                        } catch (_: Throwable) {
                        }
                    }
                }
                val settings = ScanSettings.Builder()
                    .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
                    .build()
                val filters = listOf(
                    ScanFilter.Builder().setDeviceName("HBB" + batteryNo).build(),
                    ScanFilter.Builder().setDeviceName("HB" + batteryNo).build()
                )
                bleScanner.startScan(filters, settings, bleCallback)
            }
        } catch (_: Throwable) {
        }

        try {
            classicReceiver = object : BroadcastReceiver() {
                override fun onReceive(c: Context, intent: Intent) {
                    if (intent.action != BluetoothDevice.ACTION_FOUND) return
                    val dev: BluetoothDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                    }
                    try {
                        tryName(dev?.name)
                    } catch (_: Throwable) {
                    }
                }
            }
            val filter = IntentFilter(BluetoothDevice.ACTION_FOUND)
            if (Build.VERSION.SDK_INT >= 33) {
                context.registerReceiver(classicReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                context.registerReceiver(classicReceiver, filter)
            }
            adapter.startDiscovery()
        } catch (_: Throwable) {
        }
    }
}
