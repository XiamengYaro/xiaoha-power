package com.xiaoha.power

import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import io.flutter.plugin.common.EventChannel
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class BatteryService : Service() {
    companion object {
        const val TAG = "XiaoHaBattery"
        const val ACTION_REFRESH_NOW = "com.xiaoha.power.REFRESH_NOW"
        const val ACTION_UPDATE_ISLAND_NOW = "com.xiaoha.power.UPDATE_ISLAND_NOW"
        const val ACTION_STOP = "com.xiaoha.power.STOP"
        const val ACTION_RESTART_TIMER = "com.xiaoha.power.RESTART_TIMER"

        @Volatile var instance: BatteryService? = null
        private val listeners = mutableSetOf<EventChannel.EventSink>()
        private val mainHandler = Handler(Looper.getMainLooper())

        fun addListener(sink: EventChannel.EventSink) {
            synchronized(listeners) { listeners.add(sink) }
        }

        fun removeListener(sink: EventChannel.EventSink) {
            synchronized(listeners) { listeners.remove(sink) }
        }

        fun emitToFlutter(payload: Map<String, Any?>) {
            mainHandler.post {
                val copy = synchronized(listeners) { listeners.toList() }
                for (s in copy) {
                    try {
                        s.success(payload)
                    } catch (e: Throwable) {
                        removeListener(s)
                    }
                }
            }
        }
    }

    private lateinit var workerThread: HandlerThread
    private lateinit var worker: Handler

    private var lastBatteryNo = ""
    private var lastDetailFetchAt = 0L
    private var lastLowAlertLevel = 101

    private val periodicTask = object : Runnable {
        override fun run() {
            refreshOnce(fromForegroundService = true)
            scheduleNext()
        }
    }

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_SCREEN_ON || intent.action == Intent.ACTION_USER_PRESENT) {
                pushLatestSnapshotToFlutter()
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
        IslandBuilder.ensureChannels(this)
        workerThread = HandlerThread("xiaoha-battery-worker").apply { start() }
        worker = Handler(workerThread.looper)

        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        registerReceiver(screenReceiver, filter)

        val initialState = readCachedState()
        val initialNotif = IslandBuilder.build(this, initialState, ongoing = true)
        startForeground(IslandBuilder.NOTIF_ID, initialNotif)
        scheduleNext()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopForeground(android.app.Service.STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_REFRESH_NOW -> {
                worker.removeCallbacks(periodicTask)
                worker.post {
                    refreshOnce(fromForegroundService = false)
                    scheduleNext()
                }
            }
            ACTION_UPDATE_ISLAND_NOW -> {
                updateIslandFromPrefs()
            }
            ACTION_RESTART_TIMER, null -> {
                scheduleNext()
                updateIslandFromPrefs()
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        instance = null
        worker.removeCallbacks(periodicTask)
        workerThread.quitSafely()
        try {
            unregisterReceiver(screenReceiver)
        } catch (ignored: Throwable) {
        }
        super.onDestroy()
    }

    private fun scheduleNext() {
        worker.removeCallbacks(periodicTask)
        val normalMin = Prefs.getInt(this, Prefs.KEY_NORMAL_MINUTES, 5).coerceIn(1, 60)
        val chargeMin = Prefs.getInt(this, Prefs.KEY_CHARGE_MINUTES, 2).coerceIn(1, 60)
        val chargeStatus = readCachedState().chargeStatus
        val minutes = if (chargeStatus == 1 || chargeStatus == 4) chargeMin else normalMin
        worker.postDelayed(periodicTask, minutes * 60_000L)
        Log.i(TAG, "Next scheduled refresh in $minutes min")
    }

    private fun readCachedState(): BatteryUiState {
        val raw = Prefs.getString(this, Prefs.KEY_NATIVE_SNAPSHOT, "")
        if (raw.isNotEmpty()) {
            try {
                val j = JSONObject(raw)
                return BatteryUiState(
                    batteryNo = j.optString("batteryNo"),
                    batteryLife = j.optInt("batteryLife", -1),
                    chargeStatus = j.optInt("chargeStatus", 0),
                    model = j.optString("model"),
                    soh = j.optString("soh"),
                    remainCapacity = j.optString("remainCapacity"),
                    chargeCount = j.optString("chargeCount"),
                    activeStatus = j.optInt("activeStatus", -1),
                    chargingPower = j.optString("chargingPower"),
                    chargeTime = j.optString("chargeTime"),
                    address = j.optString("address"),
                    reportTimeText = j.optString("reportTimeText"),
                    updatedAtText = j.optString("updatedAtText")
                )
                // extra flags live in merged JSONObject below
            } catch (ignored: Throwable) {
            }
        }
        return BatteryUiState(batteryNo = Prefs.getString(this, Prefs.KEY_BATTERY_NO, ""))
    }

    private fun updateIslandFromPrefs() {
        val enabled = Prefs.getBool(this, Prefs.KEY_ISLAND_ENABLED, false)
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (enabled && IslandBuilder.isNotificationsEnabled(this)) {
            val st = readCachedState()
            nm.notify(IslandBuilder.NOTIF_ID, IslandBuilder.build(this, st, ongoing = true))
        }
    }

    private fun pushLatestSnapshotToFlutter() {
        val raw = Prefs.getString(this, Prefs.KEY_NATIVE_SNAPSHOT, "")
        if (raw.isNotEmpty()) {
            emitToFlutter(mapOf("type" to "snapshot", "snapshot" to raw))
        }
    }

    @Synchronized
    private fun refreshOnce(fromForegroundService: Boolean) {
        val ctx = applicationContext
        val batteryNo = lastBatteryNo.ifEmpty { Prefs.getString(ctx, Prefs.KEY_BATTERY_NO, "") }
        if (batteryNo.isEmpty()) return
        lastBatteryNo = batteryNo
        val token = Prefs.getString(ctx, Prefs.KEY_TOKEN, "")
        if (token.isEmpty()) return

        val lock = acquireShortWakeLock()
        try {
            val cityCode = Prefs.getString(ctx, Prefs.KEY_CITY_CODE, "")
            val prev = readCachedState()
            var lifeResp: JSONObject? = null
            var detail: JSONObject? = null
            var errorMsg = ""
            var authExpired = false

            try {
                lifeResp = BatteryApi.fetchBatteryLife(ctx, batteryNo, cityCode, null, prev.chargeStatus)
            } catch (e: BatteryApi.ApiException) {
                errorMsg = e.message ?: "电量查询失败"
                if (e.code == 103) authExpired = true
            } catch (e: Exception) {
                errorMsg = e.message ?: "网络异常"
            }

            val now = System.currentTimeMillis()
            val shouldFetchDetail = prev.model.isEmpty() || (now - lastDetailFetchAt > 10 * 60_000L)
            if (shouldFetchDetail) {
                try {
                    detail = BatteryApi.fetchDetail(ctx, batteryNo, cityCode)
                    lastDetailFetchAt = now
                } catch (e: BatteryApi.ApiException) {
                    if (e.code == 103) authExpired = true
                    Log.w(TAG, "detail fetch failed: ${e.message}")
                } catch (e: Exception) {
                    Log.w(TAG, "detail fetch error: ${e.message}")
                }
            }

            val cachedRaw = Prefs.getString(ctx, Prefs.KEY_NATIVE_SNAPSHOT, "")
            val merged = if (cachedRaw.isNotEmpty()) JSONObject(cachedRaw) else JSONObject()
            merged.put("batteryNo", batteryNo)

            if (lifeResp != null) {
                val bindArr = lifeResp.optJSONArray("bindBatteries") ?: JSONArray()
                var found: JSONObject? = null
                for (i in 0 until bindArr.length()) {
                    val o = bindArr.optJSONObject(i) ?: continue
                    if (o.optString("batteryNo") == batteryNo || bindArr.length() == 1) {
                        found = o
                        break
                    }
                }
                if (found != null) {
                    if (found.has("batteryLife") && !found.isNull("batteryLife")) {
                        merged.put("batteryLife", found.optInt("batteryLife"))
                    }
                    if (found.has("chargeStatus") && !found.isNull("chargeStatus")) {
                        merged.put("chargeStatus", found.optInt("chargeStatus"))
                    }
                    val rt = found.opt("reportTime")
                    if (rt != null && rt != JSONObject.NULL) merged.put("rawReportTime", rt)
                }
            }

            if (detail != null) {
                merged.put("model", detail.optString("batteryTypeInfo").ifEmpty { prev.model })
                merged.put("soh", detail.optString("soh", prev.soh))
                merged.put("sohText", detail.optString("sohText", ""))
                merged.put("remainCapacity", detail.optString("remainCapacity", prev.remainCapacity))
                merged.put("chargeCount", detail.optString("chargeCount", prev.chargeCount))
                merged.put("activeStatus", detail.optInt("activeStatus", prev.activeStatus))
                merged.put("chargingPower", detail.optString("chargingPower", prev.chargingPower))
                merged.put("chargeTime", detail.optString("chargeTime", prev.chargeTime))
                if (detail.optString("endurance").isNotEmpty()) merged.put("endurance", detail.optString("endurance"))
                if (detail.optString("energyConsumption").isNotEmpty()) merged.put("energyConsumption", detail.optString("energyConsumption"))
                if (detail.optString("totalMileages").isNotEmpty()) merged.put("totalMileages", detail.optString("totalMileages"))
                merged.put("supportBell", detail.optBoolean("supportBell", false))
                merged.put("showValuation", detail.optBoolean("showValuation", true))
                merged.put("showBatteryReport", detail.optBoolean("showBatteryReport", true))
                merged.put("hasMaxChargeCurrent", detail.optBoolean("hasMaxChargeCurrent", false))
                val fm = detail.optJSONArray("failureMessage")
                if (fm != null) merged.put("failureMessage", fm)
                val dRt = detail.opt("reportTime")
                if (dRt is Number) merged.put("reportTimeMs", dRt.toLong())
            }

            val nowText = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date(now))
            merged.put("updatedAtMs", now)
            merged.put("updatedAtText", nowText)
            if (errorMsg.isNotEmpty()) merged.put("lastError", errorMsg) else merged.remove("lastError")
            Prefs.putString(ctx, Prefs.KEY_NATIVE_SNAPSHOT, merged.toString())

            val st = BatteryUiState(
                batteryNo = merged.optString("batteryNo"),
                batteryLife = merged.optInt("batteryLife", -1),
                chargeStatus = merged.optInt("chargeStatus", 0),
                model = merged.optString("model"),
                soh = merged.optString("soh"),
                remainCapacity = merged.optString("remainCapacity"),
                chargeCount = merged.optString("chargeCount"),
                activeStatus = merged.optInt("activeStatus", -1),
                chargingPower = merged.optString("chargingPower"),
                chargeTime = merged.optString("chargeTime"),
                address = merged.optString("address"),
                reportTimeText = merged.optString("reportTimeText"),
                updatedAtText = nowText
            )

            val islandEnabled = Prefs.getBool(ctx, Prefs.KEY_ISLAND_ENABLED, false)
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (islandEnabled && IslandBuilder.isNotificationsEnabled(ctx)) {
                nm.notify(IslandBuilder.NOTIF_ID, IslandBuilder.build(ctx, st, ongoing = true))
            }

            val lowEnabled = Prefs.getBool(ctx, Prefs.KEY_LOW_ALERT_ENABLED, true)
            val lowThreshold = Prefs.getInt(ctx, Prefs.KEY_LOW_ALERT_THRESHOLD, 20)
            if (lowEnabled && st.batteryLife in 0..lowThreshold && st.chargeStatus != 1) {
                if (st.batteryLife < lastLowAlertLevel) {
                    sendLowAlert(ctx, st.batteryLife)
                    lastLowAlertLevel = st.batteryLife
                }
            } else if (st.batteryLife > lowThreshold + 5 || st.chargeStatus == 1) {
                lastLowAlertLevel = 101
            }

            emitToFlutter(
                mapOf(
                    "type" to "refreshResult",
                    "snapshot" to merged.toString(),
                    "authExpired" to authExpired
                )
            )
        } finally {
            releaseLock(lock)
        }
    }

    private fun sendLowAlert(ctx: Context, level: Int) {
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val pi = PendingIntent.getActivity(
            ctx, 1002, Intent(ctx, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val icon = android.graphics.drawable.Icon.createWithResource(ctx, R.drawable.ic_island_battery)
        val n = android.app.Notification.Builder(ctx, IslandBuilder.CHANNEL_ALERT)
            .setSmallIcon(icon)
            .setContentTitle("电池电量偏低：$level%")
            .setContentText("小哈锂电电量已低于设定阈值，请及时充电")
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()
        nm.notify(8805, n)
    }

    private fun acquireShortWakeLock(): PowerManager.WakeLock? {
        return try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            val wl = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "xiaoha:refresh").apply {
                acquire(30_000L)
            }
            wl
        } catch (ignored: Throwable) {
            null
        }
    }

    private fun releaseLock(wl: PowerManager.WakeLock?) {
        try {
            if (wl != null && wl.isHeld) wl.release()
        } catch (ignored: Throwable) {
        }
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (Prefs.getBool(context, Prefs.KEY_ISLAND_ENABLED, false) && IslandBuilder.isNotificationsEnabled(context)) {
            val i = Intent(context, BatteryService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(i)
            } else {
                context.startService(i)
            }
        }
    }
}
