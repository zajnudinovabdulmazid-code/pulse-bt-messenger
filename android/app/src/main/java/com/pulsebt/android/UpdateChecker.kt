package com.pulsebt.android

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

object UpdateChecker {
    val globalTakenUsernames = mutableSetOf("pulse", "pulse_official", "admin", "support", "official")

    private const val API_URL = "https://api.github.com/repos/zajnudinovabdulmazid-code/pulse-bt-messenger/releases/latest"
    private val ANNOUNCEMENT_SOURCES = listOf(
        "https://api.github.com/repos/zajnudinovabdulmazid-code/pulse-bt-messenger/contents/announcements.json" to "application/vnd.github.raw+json",
        "https://cdn.jsdelivr.net/gh/zajnudinovabdulmazid-code/pulse-bt-messenger@main/announcements.json" to null
    )
    private val USERNAME_SOURCES = listOf(
        "https://api.github.com/repos/zajnudinovabdulmazid-code/pulse-bt-messenger/contents/usernames.json" to "application/vnd.github.raw+json",
        "https://cdn.jsdelivr.net/gh/zajnudinovabdulmazid-code/pulse-bt-messenger@main/usernames.json" to null
    )

    fun checkSilently(context: Context, currentVersion: String, onAnnouncement: ((String, String) -> Unit)? = null) {
        if (!hasInternet(context)) return

        Thread {
            try {
                val conn = URL(API_URL).openConnection() as HttpURLConnection
                conn.connectTimeout = 6000
                conn.readTimeout = 6000
                conn.setRequestProperty("User-Agent", "Pulse-Android")
                if (conn.responseCode == 200) {
                    val body = conn.inputStream.bufferedReader().use { it.readText() }
                    val json = JSONObject(body)
                    val tag = json.optString("tag_name", "")
                    val htmlUrl = json.optString("html_url", "")
                    if (tag.isNotEmpty() && htmlUrl.isNotEmpty() && isNewer(tag, currentVersion)) {
                        showUpdateNotification(context, tag, htmlUrl)
                    }
                }
            } catch (_: Exception) {}

            if (onAnnouncement != null) {
                for ((urlStr, accept) in ANNOUNCEMENT_SOURCES) {
                    try {
                        val conn = URL(urlStr).openConnection() as HttpURLConnection
                        conn.connectTimeout = 8000
                        conn.readTimeout = 8000
                        conn.setRequestProperty("User-Agent", "Pulse-Android")
                        if (accept != null) conn.setRequestProperty("Accept", accept)
                        if (conn.responseCode == 200) {
                            val raw = conn.inputStream.bufferedReader().use { it.readText() }
                            val arr = org.json.JSONArray(raw)
                            val prefs = context.getSharedPreferences("pulse_prefs", Context.MODE_PRIVATE)
                            val seen = prefs.getStringSet("seen_announcements", emptySet())?.toMutableSet() ?: mutableSetOf()
                            var changed = false
                            for (i in 0 until arr.length()) {
                                val item = arr.getJSONObject(i)
                                val id = item.optString("id", "")
                                val text = item.optString("text", "")
                                if (id.isNotEmpty() && text.isNotEmpty() && seen.add(id)) {
                                    changed = true
                                    onAnnouncement(id, text)
                                }
                            }
                            if (changed) prefs.edit().putStringSet("seen_announcements", seen).apply()
                            break
                        }
                    } catch (_: Exception) {}
                }
            }

            for ((urlStr, accept) in USERNAME_SOURCES) {
                try {
                    val conn = URL(urlStr).openConnection() as HttpURLConnection
                    conn.connectTimeout = 8000
                    conn.readTimeout = 8000
                    conn.setRequestProperty("User-Agent", "Pulse-Android")
                    if (accept != null) conn.setRequestProperty("Accept", accept)
                    if (conn.responseCode == 200) {
                        val json = JSONObject(conn.inputStream.bufferedReader().use { it.readText() })
                        json.optJSONArray("reserved")?.let { arr -> for (i in 0 until arr.length()) globalTakenUsernames.add(arr.getString(i).lowercase()) }
                        json.optJSONArray("taken")?.let { arr -> for (i in 0 until arr.length()) globalTakenUsernames.add(arr.getString(i).lowercase()) }
                        break
                    }
                } catch (_: Exception) {}
            }
        }.start()
    }

    private fun hasInternet(context: Context): Boolean {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return false
        val net = cm.activeNetwork ?: return false
        val caps = cm.getNetworkCapabilities(net) ?: return false
        return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }

    private fun showUpdateNotification(context: Context, version: String, url: String) {
        try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
            val pi = PendingIntent.getActivity(
                context, 9001, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val notif = NotificationCompat.Builder(context, "pulse_messages")
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentTitle("Pulse ✓")
                .setContentText("Доступно обновление $version")
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setContentIntent(pi)
                .setAutoCancel(true)
                .build()
            nm.notify(9001, notif)
        } catch (_: Exception) {}
    }

    private fun isNewer(remote: String, current: String): Boolean {
        val r = remote.trimStart('v', 'V').split(".").mapNotNull { it.toIntOrNull() }
        val c = current.trimStart('v', 'V').split(".").mapNotNull { it.toIntOrNull() }
        val n = maxOf(r.size, c.size)
        for (i in 0 until n) {
            val rv = r.getOrElse(i) { 0 }
            val cv = c.getOrElse(i) { 0 }
            if (rv != cv) return rv > cv
        }
        return false
    }
}
