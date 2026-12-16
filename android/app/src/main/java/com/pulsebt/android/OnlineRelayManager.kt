package com.pulsebt.android

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import okhttp3.*
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.URLEncoder
import java.util.concurrent.TimeUnit

data class RemoteUser(
    val username: String,
    val displayName: String,
    val bio: String,
    val verified: Boolean,
    val isOnline: Boolean,
    val extraUsernames: List<String> = emptyList()
)

class OnlineRelayManager {
    private val httpBase = "http://89.127.220.58:8080"
    private val wsUrl = "ws://89.127.220.58:8080/ws"
    private val client = OkHttpClient.Builder()
        .pingInterval(25, TimeUnit.SECONDS)
        .build()

    private var webSocket: WebSocket? = null
    private val _isConnected = MutableStateFlow(false)
    val isConnected: StateFlow<Boolean> = _isConnected

    private val _searchResults = MutableStateFlow<List<RemoteUser>>(emptyList())
    val searchResults: StateFlow<List<RemoteUser>> = _searchResults

    var onMessageReceived: ((id: String, fromUser: String, payload: String) -> Unit)? = null

    private var currentToken: String = ""

    fun connect(jwtToken: String) {
        if (jwtToken.isBlank()) return
        currentToken = jwtToken
        webSocket?.close(1000, "reconnect")
        val req = Request.Builder().url(wsUrl).build()
        webSocket = client.newWebSocket(req, object : WebSocketListener() {
            override fun onOpen(ws: WebSocket, response: Response) {
                val authObj = JSONObject().put("type", "auth").put("token", jwtToken)
                ws.send(authObj.toString())
                pullPendingMessages()
            }

            override fun onMessage(ws: WebSocket, text: String) {
                try {
                    val json = JSONObject(text)
                    when (json.optString("type")) {
                        "auth_ok" -> _isConnected.value = true
                        "msg" -> {
                            val id = json.optString("id")
                            val from = json.optString("from")
                            val payload = json.optString("payload")
                            if (from.isNotEmpty() && payload.isNotEmpty()) {
                                onMessageReceived?.invoke(id, from, payload)
                            }
                        }
                    }
                } catch (_: Exception) {}
            }

            override fun onClosed(ws: WebSocket, code: Int, reason: String) {
                _isConnected.value = false
            }

            override fun onFailure(ws: WebSocket, t: Throwable, response: Response?) {
                _isConnected.value = false
            }
        })
    }

    fun pullPendingMessages() {
        if (currentToken.isBlank()) return
        val req = Request.Builder()
            .url("$httpBase/api/messages/pending")
            .header("Authorization", "Bearer $currentToken")
            .get()
            .build()
        client.newCall(req).enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) {}
            override fun onResponse(call: Call, response: Response) {
                val body = response.body?.string() ?: return
                try {
                    val arr = JSONArray(body)
                    for (i in 0 until arr.length()) {
                        val o = arr.getJSONObject(i)
                        onMessageReceived?.invoke(o.optString("id"), o.optString("from"), o.optString("payload"))
                    }
                } catch (_: Exception) {}
            }
        })
    }

    fun sendMessage(id: String, toUsername: String, payload: String) {
        val clean = toUsername.trim().removePrefix("@").lowercase()
        if (currentToken.isNotBlank()) {
            val bodyJson = JSONObject().put("id", id).put("to", clean).put("payload", payload).toString()
            val reqBody = bodyJson.toRequestBody("application/json; charset=utf-8".toMediaType())
            val req = Request.Builder()
                .url("$httpBase/api/messages/send")
                .header("Authorization", "Bearer $currentToken")
                .post(reqBody)
                .build()
            client.newCall(req).enqueue(object : Callback {
                override fun onFailure(call: Call, e: IOException) {}
                override fun onResponse(call: Call, response: Response) { response.close() }
            })
        } else {
            val obj = JSONObject()
                .put("type", "msg")
                .put("id", id)
                .put("to", clean)
                .put("payload", payload)
            webSocket?.send(obj.toString())
        }
    }

    fun searchUsers(query: String) {
        val q = query.trim().removePrefix("@")
        if (q.isEmpty()) {
            _searchResults.value = emptyList()
            return
        }
        val enc = URLEncoder.encode(q, "UTF-8")
        val req = Request.Builder().url("$httpBase/api/users/search?q=$enc").get().build()
        client.newCall(req).enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) {}
            override fun onResponse(call: Call, response: Response) {
                val body = response.body?.string() ?: return
                try {
                    val arr = JSONArray(body)
                    val list = mutableListOf<RemoteUser>()
                    for (i in 0 until arr.length()) {
                        val o = arr.getJSONObject(i)
                        val extras = mutableListOf<String>()
                        val exArr = o.optJSONArray("extra_usernames")
                        if (exArr != null) {
                            for (j in 0 until exArr.length()) extras.add(exArr.optString(j))
                        }
                        list.add(
                            RemoteUser(
                                username = o.optString("username"),
                                displayName = o.optString("display_name"),
                                bio = o.optString("bio"),
                                verified = o.optBoolean("verified", false),
                                isOnline = o.optBoolean("is_online", false),
                                extraUsernames = extras
                            )
                        )
                    }
                    _searchResults.value = list
                } catch (_: Exception) {}
            }
        })
    }
}
