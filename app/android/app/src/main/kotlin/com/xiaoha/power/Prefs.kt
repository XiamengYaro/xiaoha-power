package com.xiaoha.power

import android.content.Context
import android.content.SharedPreferences

object Prefs {
    private const val FILE_NAME = "FlutterSharedPreferences"
    const val PREFIX = "flutter."

    const val KEY_TOKEN = "auth_token"
    const val KEY_TICKET = "auth_ticket"
    const val KEY_GUID = "auth_guid"
    const val KEY_USER_NEW_ID = "auth_user_new_id"
    const val KEY_MOBILE = "auth_mobile"
    const val KEY_CITY_CODE = "city_code"

    const val KEY_BATTERY_NO = "battery_no"
    const val KEY_ISLAND_ENABLED = "island_enabled"
    const val KEY_NORMAL_MINUTES = "island_normal_minutes"
    const val KEY_CHARGE_MINUTES = "island_charge_minutes"
    const val KEY_LOW_ALERT_ENABLED = "low_battery_alert_enabled"
    const val KEY_LOW_ALERT_THRESHOLD = "low_battery_threshold"

    const val KEY_NATIVE_SNAPSHOT = "native_snapshot_json"

    fun sp(context: Context): SharedPreferences =
        context.getSharedPreferences(FILE_NAME, Context.MODE_PRIVATE)

    private fun nativeSp(context: Context): SharedPreferences =
        context.getSharedPreferences("xiaoha_native_prefs", Context.MODE_PRIVATE)

    fun getString(context: Context, key: String, def: String = ""): String {
        val v = nativeSp(context).getString(key, null)
        if (v != null) return v
        return try {
            sp(context).getString(PREFIX + key, def) ?: def
        } catch (e: Exception) {
            def
        }
    }

    fun getBool(context: Context, key: String, def: Boolean): Boolean {
        val ns = nativeSp(context)
        if (ns.contains(key)) return ns.getBoolean(key, def)
        return try {
            sp(context).getBoolean(PREFIX + key, def)
        } catch (e: Exception) {
            def
        }
    }

    fun getInt(context: Context, key: String, def: Int): Int {
        val ns = nativeSp(context)
        if (ns.contains(key)) return ns.getInt(key, def)
        return try {
            sp(context).getInt(PREFIX + key, def)
        } catch (e: Exception) {
            try {
                sp(context).getLong(PREFIX + key, def.toLong()).toInt()
            } catch (e2: Exception) {
                try {
                    sp(context).getString(PREFIX + key, null)?.toIntOrNull() ?: def
                } catch (e3: Exception) {
                    def
                }
            }
        }
    }

    fun putString(context: Context, key: String, value: String) {
        nativeSp(context).edit().putString(key, value).apply()
        sp(context).edit().putString(PREFIX + key, value).apply()
    }

    fun putBoolNative(context: Context, key: String, value: Boolean) {
        nativeSp(context).edit().putBoolean(key, value).apply()
        sp(context).edit().putBoolean(PREFIX + key, value).apply()
    }

    fun putIntNative(context: Context, key: String, value: Int) {
        nativeSp(context).edit().putInt(key, value).apply()
    }

    fun putInt(context: Context, key: String, value: Int) {
        sp(context).edit().putInt(PREFIX + key, value).apply()
    }
}
