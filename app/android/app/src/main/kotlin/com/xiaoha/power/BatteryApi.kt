package com.xiaoha.power

import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

object BatteryApi {
    private const val GATEWAY = "https://switchpowerapi.hellobike.com/api"
    private const val VERSION = "6.50.14"

    class ApiException(val code: Int, override val message: String) : Exception("[$code] $message")

    fun post(context: android.content.Context, action: String, params: Map<String, Any?>): JSONObject {
        val body = JSONObject()
        body.put("action", action)
        body.put("systemCode", "62")
        body.put("version", VERSION)
        body.put("appVersion", "7.1.0")
        body.put("token", Prefs.getString(context, Prefs.KEY_TOKEN))
        body.put("ticket", Prefs.getString(context, Prefs.KEY_TICKET))
        body.put("chaosChangeBattery", true)
        body.put("os", "android")
        body.put("appName", "AppHelloPowerAliMP")
        for ((k, v) in params) {
            if (v != null) body.put(k, v) else body.put(k, JSONObject.NULL)
        }

        val encodedAction = URLEncoder.encode(action, "UTF-8")
        val url = URL("$GATEWAY?action=$encodedAction")
        val conn = (url.openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = 12000
            readTimeout = 15000
            doOutput = true
            setRequestProperty("Content-Type", "application/json; charset=utf-8")
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Origin", "https://m.hellobike.com")
            setRequestProperty("Referer", "https://m.hellobike.com/AppHelloPowerSaaSH5/latest/index.html")
            setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 17; 24129PN74C) AppleWebKit/537.36 Chrome/131.0 Mobile Safari/537.36 XiaoHaPower/1.0")
        }

        try {
            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { writer ->
                writer.write(body.toString())
                writer.flush()
            }
            val stream = if (conn.responseCode in 200..299) conn.inputStream else (conn.errorStream ?: conn.inputStream)
            val raw = BufferedReader(InputStreamReader(stream, Charsets.UTF_8)).use { it.readText() }
            if (raw.trimStart().startsWith("<")) {
                throw ApiException(conn.responseCode, "网关返回非 JSON 响应 (HTTP ${conn.responseCode})")
            }
            val json = try {
                JSONObject(raw)
            } catch (e: Exception) {
                throw ApiException(conn.responseCode, "响应解析失败: ${raw.take(120)}")
            }
            val code = json.optInt("code", -999)
            if (code == 0) return json
            val msg = json.optString("msg").ifEmpty { json.optString("message", "未知错误") }
            throw ApiException(code, msg)
        } finally {
            conn.disconnect()
        }
    }

    /** Fetches cloud battery life + charge status for one battery. */
    fun fetchBatteryLife(context: android.content.Context, batteryNo: String, cityCode: String, btLevel: Int? = null, chargeStatus: Int = 0): JSONObject {
        val item = JSONObject()
            .put("batteryNo", batteryNo)
            .put("chargeStatus", chargeStatus)
            .put("batteryLife", btLevel ?: JSONObject.NULL)
        val arr = JSONArray().put(item)
        val params = mutableMapOf<String, Any?>(
            "batteries" to arr,
            "sellType" to 1,
            "waitBatteryLifeCmdResultFlag" to true
        )
        if (cityCode.isNotEmpty()) params["cityCode"] = cityCode
        val resp = post(context, "switchpower.user.getBatteryLifeInfo", params)
        return resp.optJSONObject("data") ?: JSONObject()
    }

    fun fetchDetail(context: android.content.Context, batteryNo: String, cityCode: String): JSONObject {
        val params = mutableMapOf<String, Any?>("batteryNo" to batteryNo)
        if (cityCode.isNotEmpty()) params["cityCode"] = cityCode
        val resp = post(context, "switchpower.sell.batteryInfo.detail", params)
        return resp.optJSONObject("data") ?: JSONObject()
    }
}
