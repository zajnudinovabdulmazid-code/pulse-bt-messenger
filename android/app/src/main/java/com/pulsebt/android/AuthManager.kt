package com.pulsebt.android

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Base64
import androidx.compose.runtime.mutableStateOf
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

class AuthManager(private val context: Context) {
    private val prefs = context.getSharedPreferences("pulse_auth", Context.MODE_PRIVATE)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val baseUrl = "http://89.127.220.58:8080"

    val isAuthenticated = mutableStateOf(!prefs.getString("jwt", "").isNullOrEmpty())
    val isOfflineGuest = mutableStateOf(false)
    val email = mutableStateOf(prefs.getString("email", "") ?: "")
    val statusMessage = mutableStateOf("")
    val isLoading = mutableStateOf(false)

    val token: String? get() = prefs.getString("jwt", null)

    fun continueOffline() {
        isOfflineGuest.value = true
    }

    fun logout() {
        prefs.edit().clear().apply()
        isAuthenticated.value = false
        isOfflineGuest.value = false
        email.value = ""
    }

    fun sendVerificationCode(targetEmail: String) {
        isLoading.value = true
        statusMessage.value = ""
        Thread {
            try {
                val res = postJson("$baseUrl/api/send-code", JSONObject().put("email", targetEmail))
                mainHandler.post {
                    isLoading.value = false
                    statusMessage.value = res.optString("error", "").ifEmpty { "✓ 6-значный код отправлен на $targetEmail" }
                }
            } catch (_: Exception) {
                mainHandler.post { isLoading.value = false; statusMessage.value = "Нет связи с сервером" }
            }
        }.start()
    }

    fun register(
        targetEmail: String,
        password: String,
        code: String,
        username: String,
        displayName: String,
        publicKey: String,
        onSuccess: (String, String, String, String) -> Unit
    ) {
        isLoading.value = true
        statusMessage.value = ""
        Thread {
            try {
                val body = JSONObject().apply {
                    put("email", targetEmail)
                    put("password", password)
                    put("code", code)
                    put("username", username)
                    put("display_name", displayName.ifBlank { username })
                    put("public_key", publicKey)
                }
                val res = postJson("$baseUrl/api/register", body)
                mainHandler.post {
                    isLoading.value = false
                    val err = res.optString("error", "")
                    if (err.isNotEmpty()) {
                        statusMessage.value = err
                    } else {
                        val tok = res.optString("token", "")
                        val u = res.optJSONObject("user")
                        if (tok.isNotEmpty() && u != null) {
                            prefs.edit().putString("jwt", tok).putString("email", targetEmail).putString("secret", password).apply()
                            email.value = targetEmail
                            isAuthenticated.value = true
                            onSuccess(u.optString("username"), u.optString("display_name"), u.optString("bio"), u.optString("avatar", "🤖"))
                        }
                    }
                }
            } catch (_: Exception) {
                mainHandler.post { isLoading.value = false; statusMessage.value = "Нет связи с сервером" }
            }
        }.start()
    }

    fun login(targetEmail: String, password: String, publicKey: String, onSuccess: (String, String, String, String) -> Unit) {
        isLoading.value = true
        statusMessage.value = ""
        Thread {
            try {
                val body = JSONObject().apply {
                    put("email", targetEmail)
                    put("password", password)
                    put("public_key", publicKey)
                }
                val res = postJson("$baseUrl/api/login", body)
                mainHandler.post {
                    isLoading.value = false
                    val err = res.optString("error", "")
                    if (err.isNotEmpty()) {
                        statusMessage.value = err
                    } else {
                        val tok = res.optString("token", "")
                        val u = res.optJSONObject("user")
                        if (tok.isNotEmpty() && u != null) {
                            prefs.edit().putString("jwt", tok).putString("email", targetEmail).putString("secret", password).apply()
                            email.value = targetEmail
                            isAuthenticated.value = true
                            onSuccess(u.optString("username"), u.optString("display_name"), u.optString("bio"), u.optString("avatar", "🤖"))
                        }
                    }
                }
            } catch (_: Exception) {
                mainHandler.post { isLoading.value = false; statusMessage.value = "Нет связи с сервером" }
            }
        }.start()
    }

    private fun postJson(urlStr: String, body: JSONObject): JSONObject {
        val conn = URL(urlStr).openConnection() as HttpURLConnection
        conn.requestMethod = "POST"
        conn.doOutput = true
        conn.connectTimeout = 8000
        conn.readTimeout = 8000
        conn.setRequestProperty("Content-Type", "application/json")
        conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
        val stream = if (conn.responseCode in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader()?.use { it.readText() } ?: "{}"
        return JSONObject(text)
    }
}
