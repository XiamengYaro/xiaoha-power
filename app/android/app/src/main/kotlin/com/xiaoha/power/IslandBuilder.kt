package com.xiaoha.power

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object IslandBuilder {
    const val CHANNEL_LIVE = "xiaoha_battery_live_v2"
    const val CHANNEL_ALERT = "xiaoha_battery_alert"
    const val NOTIF_ID = 8801

    fun ensureChannels(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val live = NotificationChannel(CHANNEL_LIVE, "电池实时电量（灵动岛）", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "在灵动岛和锁屏显示电池实时电量（平时也会显示）"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        val alert = NotificationChannel(CHANNEL_ALERT, "电池低电量提醒", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "电池电量低于设定阈值时提醒"
        }
        nm.createNotificationChannel(live)
        nm.createNotificationChannel(alert)
    }

    fun canPostPromoted(context: Context): Boolean {
        return try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 37) nm.canPostPromotedNotifications() else false
        } catch (e: Throwable) {
            false
        }
    }

    fun isNotificationsEnabled(context: Context): Boolean {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return nm.areNotificationsEnabled()
    }

    fun build(context: Context, state: BatteryUiState, ongoing: Boolean = true): Notification {
        ensureChannels(context)
        val icon = Icon.createWithResource(context, R.drawable.ic_island_battery)
        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("from_island", true)
        }
        val pi = PendingIntent.getActivity(
            context, 1001, openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val pct = state.batteryLife
        val charging = state.chargeStatus == 1 || state.chargeStatus == 4
        val low = pct in 0..20

        val shortText = when {
            pct < 0 -> "电量未知"
            charging -> "充电 $pct%"
            else -> "电量 $pct%"
        }
        val title = when {
            charging -> "小哈锂电充电中"
            low -> "小哈锂电 · 电量偏低"
            else -> "小哈锂电"
        }
        val subText = buildString {
            if (state.model.isNotEmpty()) append(state.model)
            if (state.soh.isNotEmpty()) {
                if (isNotEmpty()) append(" · ")
                append("健康度 ${state.soh}%")
            }
        }
        val bodyText = buildString {
            if (pct >= 0) append("剩余电量 $pct%") else append("正在获取电量...")
            if (state.remainCapacity.isNotEmpty()) append("  ·  ${state.remainCapacity}")
        }
        val extraInfo = when {
            charging && state.chargeTime.isNotEmpty() -> "充电 ${state.chargingPower.ifEmpty { "-" }} · 预计 ${state.chargeTime}"
            state.address.isNotEmpty() -> state.address.take(28)
            state.reportTimeText.isNotEmpty() -> "上报于 ${state.reportTimeText}"
            else -> "小哈锂电实时同步中"
        }

        // Promoted Ongoing requires a promotable style (ProgressStyle / BigTextStyle / MetricStyle / CallStyle / none),
        // not group summary, not colorized, not custom RemoteViews.
        val progressStyle = Notification.ProgressStyle().setProgress(if (pct >= 0) pct else 0)

        val builder = Notification.Builder(context, CHANNEL_LIVE)
            .setSmallIcon(icon)
            .setContentTitle(title)
            .setContentText("$bodyText  ·  $extraInfo")
            .setSubText(subText)
            .setShortCriticalText(shortText)
            .setContentIntent(pi)
            .setOnlyAlertOnce(true)
            .setAutoCancel(!ongoing)
            .setOngoing(ongoing)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setCategory(Notification.CATEGORY_STATUS)
            .setStyle(progressStyle)

        if (Build.VERSION.SDK_INT >= 37) {
            builder.setRequestPromotedOngoing(ongoing)
        }
        return builder.build()
    }

    fun formatHms(millis: Long): String {
        if (millis <= 0L) return ""
        return SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date(millis))
    }

    fun formatFull(millis: Long): String {
        if (millis <= 0L) return ""
        return SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault()).format(Date(millis))
    }
}

data class BatteryUiState(
    val batteryNo: String = "",
    val batteryLife: Int = -1,
    val chargeStatus: Int = 0,
    val model: String = "",
    val soh: String = "",
    val remainCapacity: String = "",
    val chargeCount: String = "",
    val activeStatus: Int = -1,
    val chargingPower: String = "",
    val chargeTime: String = "",
    val address: String = "",
    val reportTimeText: String = "",
    val updatedAtText: String = ""
)
