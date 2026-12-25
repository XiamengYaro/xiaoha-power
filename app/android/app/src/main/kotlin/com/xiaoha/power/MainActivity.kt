package com.xiaoha.power

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.xiaoha.power/native"
        private const val EVENT_CHANNEL = "com.xiaoha.power/events"
        private const val REQ_BT_PERMISSIONS = 6101
        private var pendingBtResult: MethodChannel.Result? = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL).setMethodCallHandler(NativeBridge(this, this))
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                private var sinkRef: EventChannel.EventSink? = null
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    if (events != null) {
                        sinkRef = events
                        BatteryService.addListener(events)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    sinkRef?.let { BatteryService.removeListener(it) }
                    sinkRef = null
                }
            }
        )
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_BT_PERMISSIONS) {
            val granted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingBtResult?.success(granted)
            pendingBtResult = null
        }
    }

    class NativeBridge(private val context: Context, private val activityRef: MainActivity) : MethodChannel.MethodCallHandler {
        override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
            when (call.method) {
                "getCapabilityStatus" -> {
                    val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    result.success(
                        mapOf(
                            "sdkInt" to Build.VERSION.SDK_INT,
                            "notificationsEnabled" to nm.areNotificationsEnabled(),
                            "canPostPromoted" to IslandBuilder.canPostPromoted(context),
                            "islandEnabled" to Prefs.getBool(context, Prefs.KEY_ISLAND_ENABLED, false),
                            "batteryOptimizationIgnored" to isIgnoringBatteryOptimizations(),
                            "serviceRunning" to (BatteryService.instance != null)
                        )
                    )
                }
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= 33) {
                        ActivityCompat.requestPermissions(
                            activityRef,
                            arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),
                            6102
                        )
                    }
                    result.success(true)
                }
                "openNotificationSettings" -> {
                    val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    context.startActivity(intent)
                    result.success(true)
                }
                "openPromotedSettings" -> {
                    val action = if (Build.VERSION.SDK_INT >= 36) {
                        "android.settings.APP_NOTIFICATION_PROMOTION_SETTINGS"
                    } else {
                        Settings.ACTION_APP_NOTIFICATION_SETTINGS
                    }
                    val intent = Intent(action).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    try {
                        context.startActivity(intent)
                    } catch (e: Exception) {
                        val fallback = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                            putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        context.startActivity(fallback)
                    }
                    result.success(true)
                }
                "openAutoStartSettings" -> {
                    val intents = listOf(
                        Intent().setClassName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"),
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
                    )
                    var launched = false
                    for (i in intents) {
                        try {
                            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            context.startActivity(i)
                            launched = true
                            break
                        } catch (ignored: Throwable) {
                        }
                    }
                    result.success(launched)
                }
                "requestIgnoreBatteryOptimizations" -> {
                    try {
                        val intent = Intent(
                            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            Uri.parse("package:${context.packageName}")
                        ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                        context.startActivity(intent)
                    } catch (e: Exception) {
                        context.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        })
                    }
                    result.success(true)
                }
                "setIslandEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    Prefs.putBoolNative(context, Prefs.KEY_ISLAND_ENABLED, enabled)
                    if (enabled) {
                        val intent = Intent(context, BatteryService::class.java)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
                        else context.startService(intent)
                        context.startService(Intent(context, BatteryService::class.java).setAction(BatteryService.ACTION_RESTART_TIMER))
                    } else {
                        if (BatteryService.instance != null) {
                            context.startService(Intent(context, BatteryService::class.java).setAction(BatteryService.ACTION_RESTART_TIMER))
                        }
                        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        nm.cancel(IslandBuilder.NOTIF_ID)
                    }
                    result.success(true)
                }
                "updateIslandNow" -> {
                    val batteryNo = call.argument<String>("batteryNo") ?: Prefs.getString(context, Prefs.KEY_BATTERY_NO)
                    val pct = call.argument<Int>("batteryLife") ?: -1
                    val chargeStatus = call.argument<Int>("chargeStatus") ?: 0
                    val model = call.argument<String>("model") ?: ""
                    val soh = call.argument<String>("soh") ?: ""
                    val remainCapacity = call.argument<String>("remainCapacity") ?: ""
                    val chargingPower = call.argument<String>("chargingPower") ?: ""
                    val chargeTime = call.argument<String>("chargeTime") ?: ""
                    val activeStatus = call.argument<Int>("activeStatus") ?: -1
                    val address = call.argument<String>("address") ?: ""
                    val updatedAtText = call.argument<String>("updatedAtText") ?: IslandBuilder.formatHms(System.currentTimeMillis())

                    Prefs.putString(context, Prefs.KEY_BATTERY_NO, batteryNo)
                    val st = BatteryUiState(
                        batteryNo = batteryNo,
                        batteryLife = pct,
                        chargeStatus = chargeStatus,
                        model = model,
                        soh = soh,
                        remainCapacity = remainCapacity,
                        chargeCount = "",
                        activeStatus = activeStatus,
                        chargingPower = chargingPower,
                        chargeTime = chargeTime,
                        address = address,
                        reportTimeText = "",
                        updatedAtText = updatedAtText
                    )
                    val raw = Prefs.getString(context, Prefs.KEY_NATIVE_SNAPSHOT, "")
                    val j = try { if (raw.isNotEmpty()) org.json.JSONObject(raw) else org.json.JSONObject() } catch (e: Exception) { org.json.JSONObject() }
                    j.put("batteryNo", st.batteryNo)
                    if (pct >= 0) j.put("batteryLife", pct)
                    j.put("chargeStatus", chargeStatus)
                    if (model.isNotEmpty()) j.put("model", model)
                    if (soh.isNotEmpty()) j.put("soh", soh)
                    if (remainCapacity.isNotEmpty()) j.put("remainCapacity", remainCapacity)
                    j.put("activeStatus", activeStatus)
                    if (chargingPower.isNotEmpty()) j.put("chargingPower", chargingPower)
                    if (chargeTime.isNotEmpty()) j.put("chargeTime", chargeTime)
                    if (address.isNotEmpty()) j.put("address", address)
                    val chargeCount = call.argument<String>("chargeCount") ?: ""
                    val supportBell = call.argument<Boolean>("supportBell")
                    if (chargeCount.isNotEmpty()) j.put("chargeCount", chargeCount)
                    if (supportBell != null) j.put("supportBell", supportBell)
                    j.put("updatedAtText", updatedAtText.ifEmpty { IslandBuilder.formatHms(System.currentTimeMillis()) })
                    j.put("updatedAtMs", System.currentTimeMillis())
                    Prefs.putString(context, Prefs.KEY_NATIVE_SNAPSHOT, j.toString())

                    val enabled = Prefs.getBool(context, Prefs.KEY_ISLAND_ENABLED, false)
                    val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    if (enabled && IslandBuilder.isNotificationsEnabled(context)) {
                        nm.notify(IslandBuilder.NOTIF_ID, IslandBuilder.build(context, st, ongoing = true))
                        if (BatteryService.instance != null) {
                            context.startService(Intent(context, BatteryService::class.java).setAction(BatteryService.ACTION_UPDATE_ISLAND_NOW))
                        }
                    }
                    result.success(true)
                }
                "startService" -> {
                    val intent = Intent(context, BatteryService::class.java)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
                    else context.startService(intent)
                    result.success(true)
                }
                "stopService" -> {
                    if (BatteryService.instance != null) {
                        context.startService(Intent(context, BatteryService::class.java).setAction(BatteryService.ACTION_STOP))
                    }
                    val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    nm.cancel(IslandBuilder.NOTIF_ID)
                    result.success(true)
                }
                "refreshNow" -> {
                    if (BatteryService.instance != null) {
                        context.startService(Intent(context, BatteryService::class.java).setAction(BatteryService.ACTION_REFRESH_NOW))
                    }
                    result.success(true)
                }
                "syncTokenToNative" -> {
                    val token = call.argument<String>("token") ?: ""
                    val ticket = call.argument<String>("ticket") ?: ""
                    val guid = call.argument<String>("guid") ?: ""
                    val userNewId = call.argument<String>("userNewId") ?: ""
                    val mobile = call.argument<String>("mobile") ?: ""
                    Prefs.putString(context, Prefs.KEY_TOKEN, token)
                    Prefs.putString(context, Prefs.KEY_TICKET, ticket)
                    Prefs.putString(context, Prefs.KEY_GUID, guid)
                    Prefs.putString(context, Prefs.KEY_USER_NEW_ID, userNewId)
                    Prefs.putString(context, Prefs.KEY_MOBILE, mobile)
                    result.success(true)
                }
                "setCityCode" -> {
                    Prefs.putString(context, Prefs.KEY_CITY_CODE, call.argument<String>("cityCode") ?: "")
                    result.success(true)
                }
                "saveNativeConfig" -> {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                    for ((k, v) in args) {
                        val key = k?.toString() ?: continue
                        when (v) {
                            is Boolean -> Prefs.putBoolNative(context, key, v)
                            is Int -> Prefs.putIntNative(context, key, v)
                            is Long -> Prefs.putIntNative(context, key, v.toInt())
                            is String -> Prefs.putString(context, key, v)
                        }
                    }
                    if (BatteryService.instance != null) {
                        context.startService(Intent(context, BatteryService::class.java).setAction(BatteryService.ACTION_RESTART_TIMER))
                    }
                    result.success(true)
                }
                "getNativeSnapshot" -> {
                    result.success(Prefs.getString(context, Prefs.KEY_NATIVE_SNAPSHOT, ""))
                }
                "getNativeConfigInt" -> {
                    val key = call.argument<String>("key") ?: ""
                    val def = call.argument<Int>("default") ?: 0
                    result.success(Prefs.getInt(context, key, def))
                }
                "getWebViewCookies" -> {
                    try {
                        val cm = android.webkit.CookieManager.getInstance()
                        val c1 = cm.getCookie("https://m.hellobike.com") ?: ""
                        val c2 = cm.getCookie("https://api.hellobike.com") ?: ""
                        val c3 = cm.getCookie("https://hellobike.com") ?: ""
                        val all = listOf(c1, c2, c3).filter { it.isNotEmpty() }.joinToString("; ")
                        result.success(all)
                    } catch (e: Throwable) {
                        result.success("")
                    }
                }
                "requestBtPermissions" -> {
                    val perms = mutableListOf<String>()
                    if (Build.VERSION.SDK_INT >= 31) {
                        perms.add(android.Manifest.permission.BLUETOOTH_SCAN)
                        perms.add(android.Manifest.permission.BLUETOOTH_CONNECT)
                    } else {
                        perms.add(android.Manifest.permission.ACCESS_FINE_LOCATION)
                    }
                    pendingBtResult = result
                    ActivityCompat.requestPermissions(activityRef, perms.toTypedArray(), REQ_BT_PERMISSIONS)
                }
                "scanBtLevel" -> {
                    val batteryNo = call.argument<String>("batteryNo") ?: ""
                    if (batteryNo.isEmpty()) {
                        result.success(mapOf("level" to null, "message" to "电池编号为空"))
                        return
                    }
                    BtScanner.scanLevel(context, batteryNo) { level, msg ->
                        result.success(mapOf("level" to level, "message" to msg))
                    }
                }
                else -> result.notImplemented()
            }
        }

        private fun isIgnoringBatteryOptimizations(): Boolean {
            val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
            return pm.isIgnoringBatteryOptimizations(context.packageName)
        }
    }
}
