package com.pulsebt.android

import android.Manifest
import android.net.Uri
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.tech.Ndef
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

class MainActivity : ComponentActivity(), NfcAdapter.ReaderCallback {

    private lateinit var mesh: BleMeshManager
    private lateinit var auth: AuthManager
    private var nfcAdapter: NfcAdapter? = null
    private val nfcStatusText = mutableStateOf("")

    private val permLauncher = registerForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) {
        mesh.startBle()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        mesh = BleMeshManager(this)
        auth = AuthManager(this)
        nfcAdapter = NfcAdapter.getDefaultAdapter(this)
        val pollHandler = android.os.Handler(android.os.Looper.getMainLooper())
        val pollTask = object : Runnable {
            override fun run() {
                UpdateChecker.checkSilently(this@MainActivity, "2.1.1", mesh.myUsername.value) { id, text ->
                    mesh.deliverOfficialAnnouncement(id, text)
                }
                pollHandler.postDelayed(this, 15_000L)
            }
        }
        pollHandler.post(pollTask)

        val perms = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_ADVERTISE,
                Manifest.permission.BLUETOOTH_CONNECT
            )
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        permLauncher.launch(perms)

        setContent {
            PulseTheme(useMaterialYou = mesh.useMaterialYou.value) {
                if (auth.isAuthenticated.value || auth.isOfflineGuest.value) {
                    PulseRootScreen(mesh = mesh, nfcStatus = nfcStatusText.value)
                } else {
                    AndroidAuthScreen(auth = auth, mesh = mesh)
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        nfcAdapter?.enableReaderMode(
            this,
            this,
            NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_NFC_B,
            null
        )
    }

    override fun onPause() {
        super.onPause()
        nfcAdapter?.disableReaderMode(this)
    }

    override fun onTagDiscovered(tag: Tag?) {
        val ndef = Ndef.get(tag) ?: return
        try {
            ndef.connect()
            val msg = ndef.ndefMessage ?: return
            for (record in msg.records) {
                val uri = record.toUri() ?: continue
                if (uri.scheme == "pulsebt") {
                    val id = uri.getQueryParameter("id") ?: continue
                    val name = uri.getQueryParameter("name") ?: "NFC Собеседник"
                    val avatar = uri.getQueryParameter("avatar") ?: "⚡️"
                    runOnUiThread {
                        mesh.addNfcPeer(id, name, avatar)
                        nfcStatusText.value = "Добавлен по NFC: $name"
                    }
                    break
                }
            }
        } catch (_: Exception) {
        } finally {
            try { ndef.close() } catch (_: Exception) {}
        }
    }
}

@Composable
fun AndroidAuthScreen(auth: AuthManager, mesh: BleMeshManager) {
    var isRegister by remember { mutableStateOf(true) }
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var code by remember { mutableStateOf("") }
    var username by remember { mutableStateOf("") }
    var displayName by remember { mutableStateOf("") }

    Column(
        modifier = Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Text("💠", fontSize = 54.sp)
        Text("Pulse", fontSize = 32.sp, fontWeight = FontWeight.Bold)
        Text("Zero-Knowledge • Онлайн + Bluetooth", fontSize = 13.sp, color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.6f))
        Spacer(Modifier.height(16.dp))

        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            FilterChip(selected = isRegister, onClick = { isRegister = true }, label = { Text("Регистрация") })
            FilterChip(selected = !isRegister, onClick = { isRegister = false }, label = { Text("Вход") })
        }
        Spacer(Modifier.height(12.dp))

        OutlinedTextField(value = email, onValueChange = { email = it }, label = { Text("Email") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
        Spacer(Modifier.height(8.dp))
        OutlinedTextField(value = password, onValueChange = { password = it }, label = { Text("Пароль (мин. 6 символов)") }, modifier = Modifier.fillMaxWidth(), singleLine = true)

        if (isRegister) {
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(value = code, onValueChange = { code = it }, label = { Text("Код (6 цифр)") }, modifier = Modifier.weight(1f), singleLine = true)
                Button(onClick = { auth.sendVerificationCode(email) }, enabled = email.contains("@") && !auth.isLoading.value) {
                    Text("Код")
                }
            }
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(value = username, onValueChange = { username = it }, label = { Text("@юзернейм") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(value = displayName, onValueChange = { displayName = it }, label = { Text("Имя") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
        }

        if (auth.statusMessage.value.isNotEmpty()) {
            Spacer(Modifier.height(8.dp))
            Text(auth.statusMessage.value, fontSize = 13.sp, color = MaterialTheme.colorScheme.primary)
        }

        Spacer(Modifier.height(14.dp))
        Button(
            onClick = {
                if (isRegister) {
                    auth.register(email, password, code, username, displayName, mesh.crypto.publicKeyBase64) { u, n, b, a ->
                        mesh.updateProfile(n, a, u, b)
                    }
                } else {
                    auth.login(email, password, mesh.crypto.publicKeyBase64) { u, n, b, a ->
                        mesh.updateProfile(n, a, u, b)
                    }
                }
            },
            enabled = !auth.isLoading.value,
            modifier = Modifier.fillMaxWidth()
        ) {
            Text(if (auth.isLoading.value) "Подключение..." else if (isRegister) "Создать аккаунт" else "Войти")
        }

        TextButton(onClick = { auth.continueOffline() }) {
            Text("Продолжить офлайн (только Bluetooth)")
        }
    }
}

@Composable
fun PulseRootScreen(mesh: BleMeshManager, nfcStatus: String) {
    var selectedTab by remember { mutableIntStateOf(0) }
    var activeRoom by remember { mutableStateOf<ChatRoom?>(null) }
    var showCreateGroup by remember { mutableStateOf(false) }

    if (activeRoom != null) {
        ChatScreen(
            mesh = mesh,
            room = activeRoom!!,
            onBack = { activeRoom = null }
        )
        return
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        bottomBar = {
            NavigationBar(containerColor = MaterialTheme.colorScheme.surface) {
                NavigationBarItem(
                    selected = selectedTab == 0,
                    onClick = { selectedTab = 0 },
                    icon = { Icon(Icons.Default.BluetoothSearching, null) },
                    label = { Text("Рядом") }
                )
                NavigationBarItem(
                    selected = selectedTab == 1,
                    onClick = { selectedTab = 1 },
                    icon = { Icon(Icons.Default.Chat, null) },
                    label = { Text("Чаты") }
                )
                NavigationBarItem(
                    selected = selectedTab == 2,
                    onClick = { selectedTab = 2 },
                    icon = { Icon(Icons.Default.CellTower, null) },
                    label = { Text("Эфир") }
                )
                NavigationBarItem(
                    selected = selectedTab == 3,
                    onClick = { selectedTab = 3 },
                    icon = { Icon(Icons.Default.Settings, null) },
                    label = { Text("Настройки") }
                )
            }
        }
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            when (selectedTab) {
                0 -> RadarTab(mesh, nfcStatus, onOpenRoom = { activeRoom = it }, onCreateGroup = { showCreateGroup = true })
                1 -> ChatsTab(mesh, onOpenRoom = { activeRoom = it }, onCreateGroup = { showCreateGroup = true })
                2 -> ChatScreen(
                    mesh = mesh,
                    room = ChatRoom(id = "global", title = "Общий эфир", avatar = "📡", isGroup = true),
                    onBack = null
                )
                3 -> SettingsTab(mesh)
            }
        }
    }

    if (showCreateGroup) {
        CreateGroupDialog(
            mesh = mesh,
            onDismiss = { showCreateGroup = false },
            onCreated = {
                showCreateGroup = false
                activeRoom = it
            }
        )
    }
}

@Composable
fun RadarTab(mesh: BleMeshManager, nfcStatus: String, onOpenRoom: (ChatRoom) -> Unit, onCreateGroup: () -> Unit) {
    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.weight(1f)) {
                Text("Pulse", fontSize = 28.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                Text("BLE + NFC (Android ↔ Android / iPhone)", fontSize = 13.sp, color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.65f))
            }
            IconButton(onClick = onCreateGroup) {
                Icon(Icons.Default.GroupAdd, contentDescription = "Создать группу")
            }
        }

        Spacer(Modifier.height(14.dp))

        Card(
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
            shape = RoundedCornerShape(22.dp),
            modifier = Modifier.fillMaxWidth()
        ) {
            Column(modifier = Modifier.padding(18.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Icon(Icons.Default.Nfc, contentDescription = null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(34.dp))
                Spacer(Modifier.height(6.dp))
                Text("NFC активен: приложи телефоны спинками", fontSize = 14.sp, fontWeight = FontWeight.Medium)
                if (nfcStatus.isNotEmpty()) {
                    Spacer(Modifier.height(4.dp))
                    Text(nfcStatus, fontSize = 12.sp, color = MaterialTheme.colorScheme.primary)
                }
            }
        }

        Spacer(Modifier.height(14.dp))

        val pulsePeers = mesh.nearbyPeers.filter { it.hasPulseApp }
        val otherPeers = mesh.nearbyPeers.filter { !it.hasPulseApp }

        LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                Text(
                    "С приложением Pulse (${pulsePeers.size})",
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = MaterialTheme.colorScheme.primary
                )
            }
            if (pulsePeers.isEmpty()) {
                item {
                    Text(
                        "Ищем устройства с Pulse рядом...",
                        fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.55f)
                    )
                }
            }
            items(pulsePeers) { peer ->
                Card(
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                    shape = RoundedCornerShape(18.dp),
                    modifier = Modifier.fillMaxWidth().clickable { onOpenRoom(mesh.openDirectChat(peer)) }
                ) {
                    Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            modifier = Modifier.size(44.dp).clip(CircleShape).background(MaterialTheme.colorScheme.surfaceVariant),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(peer.avatar, fontSize = 22.sp)
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(peer.name, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
                            Text(
                                "🔒 ${peer.transportLabel} • ${if (peer.isConnected) "В сети" else "Рядом"}",
                                fontSize = 12.sp,
                                color = if (peer.isConnected) TelegramColors.OnlineGreen else MaterialTheme.colorScheme.primary
                            )
                        }
                        Icon(Icons.Default.ChevronRight, null)
                    }
                }
            }

            if (otherPeers.isNotEmpty()) {
                item {
                    Spacer(Modifier.height(6.dp))
                    Text(
                        "Другие Bluetooth рядом (${otherPeers.size})",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.55f)
                    )
                }
                items(otherPeers) { peer ->
                    Card(
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface.copy(alpha = 0.7f)),
                        shape = RoundedCornerShape(16.dp),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(modifier = Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(peer.avatar, fontSize = 20.sp)
                            Spacer(Modifier.width(12.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(peer.name, fontSize = 15.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f))
                                Text("Нет приложения Pulse", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.45f))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun ChatsTab(mesh: BleMeshManager, onOpenRoom: (ChatRoom) -> Unit, onCreateGroup: () -> Unit) {
    var showCreateStory by remember { mutableStateOf(false) }
    var viewingStory by remember { mutableStateOf<PulseStory?>(null) }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            Text("Чаты", fontSize = 28.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            FilledTonalButton(onClick = { showCreateStory = true }) {
                Text("+ История")
            }
            Spacer(Modifier.width(8.dp))
            FilledTonalButton(onClick = onCreateGroup) {
                Icon(Icons.Default.Add, null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(4.dp))
                Text("Группа")
            }
        }
        if (mesh.stories.isNotEmpty()) {
            Spacer(Modifier.height(10.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                mesh.stories.take(5).forEach { story ->
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier.clickable { viewingStory = story }
                    ) {
                        Box(
                            modifier = Modifier.size(50.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primary.copy(alpha = 0.25f)),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(story.authorAvatar, fontSize = 24.sp)
                        }
                        Text(story.authorName, fontSize = 11.sp, maxLines = 1)
                    }
                }
            }
        }
        Spacer(Modifier.height(14.dp))
        LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            items(mesh.rooms) { room ->
                Card(
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                    shape = RoundedCornerShape(18.dp),
                    modifier = Modifier.fillMaxWidth().clickable { onOpenRoom(room) }
                ) {
                    Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(room.avatar, fontSize = 24.sp)
                        Spacer(Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(room.title, fontWeight = FontWeight.SemiBold)
                            Text(room.lastMessageText, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f), maxLines = 1)
                        }
                    }
                }
            }
        }
    }

    if (showCreateStory) {
        var text by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { showCreateStory = false },
            title = { Text("Новая история") },
            text = { OutlinedTextField(value = text, onValueChange = { text = it }, label = { Text("Текст истории") }) },
            confirmButton = {
                Button(onClick = { mesh.postStory(text); showCreateStory = false }, enabled = text.isNotBlank()) { Text("Опубликовать") }
            },
            dismissButton = { TextButton(onClick = { showCreateStory = false }) { Text("Отмена") } }
        )
    }

    if (viewingStory != null) {
        val s = viewingStory!!
        AlertDialog(
            onDismissRequest = { viewingStory = null },
            title = { Text("${s.authorAvatar} ${s.authorName}") },
            text = { Text(s.text, fontSize = 17.sp) },
            confirmButton = { TextButton(onClick = { viewingStory = null }) { Text("Закрыть") } }
        )
    }
}

@Composable
fun ChatScreen(mesh: BleMeshManager, room: ChatRoom, onBack: (() -> Unit)?) {
    var input by remember { mutableStateOf("") }
    var ttl by remember { mutableStateOf(mesh.defaultTTL.value) }
    val messages = mesh.messagesByChat[room.id].orEmpty()

    Column(modifier = Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        Surface(color = MaterialTheme.colorScheme.surface, tonalElevation = 2.dp) {
            Row(modifier = Modifier.fillMaxWidth().padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                if (onBack != null) {
                    IconButton(onClick = onBack) { Icon(Icons.Default.ArrowBack, null) }
                }
                Text(room.avatar, fontSize = 22.sp)
                Spacer(Modifier.width(10.dp))
                Column(modifier = Modifier.weight(1f)) {
                    val fp = mesh.crypto.fingerprint(room.id)
                    Text(if (fp != null) "${room.title} $fp" else room.title, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                    Text(if (fp != null) "🔐 ECDH рукопожатие" else if (ttl == TTLOption.OFF) "BLE-чат" else "Таймер: ${ttl.label}", fontSize = 12.sp, color = MaterialTheme.colorScheme.primary)
                }
                IconButton(onClick = {
                    val values = TTLOption.entries
                    ttl = values[(values.indexOf(ttl) + 1) % values.size]
                }) {
                    Icon(Icons.Default.Timer, contentDescription = "Таймер")
                }
                IconButton(onClick = { mesh.clearChat(room.id) }) {
                    Icon(Icons.Default.Delete, contentDescription = "Очистить", tint = Color(0xFFFF6B6B))
                }
            }
        }

        LazyColumn(
            modifier = Modifier.weight(1f).padding(horizontal = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            contentPadding = PaddingValues(vertical = 12.dp)
        ) {
            items(messages, key = { it.id }) { msg ->
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = if (msg.isFromMe) Arrangement.End else Arrangement.Start
                ) {
                    Surface(
                        color = if (msg.isFromMe) MaterialTheme.colorScheme.secondary else TelegramColors.BubbleIncomingDark,
                        shape = if (msg.isFromMe) {
                            RoundedCornerShape(topStart = 17.dp, bottomStart = 17.dp, bottomEnd = 6.dp, topEnd = 17.dp)
                        } else {
                            RoundedCornerShape(topStart = 17.dp, bottomStart = 6.dp, bottomEnd = 17.dp, topEnd = 17.dp)
                        },
                        modifier = Modifier.widthIn(max = 280.dp)
                    ) {
                        Column(modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp)) {
                            if (!msg.isFromMe) {
                                Text(msg.senderName, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = TgSenderColors.forSender(msg.senderId))
                            }
                            Text(msg.text, fontSize = 17.sp, color = Color.White)
                            Row(horizontalArrangement = Arrangement.End, modifier = Modifier.align(Alignment.End)) {
                                if (msg.ttlSeconds > 0) Text("🔥 ", fontSize = 10.sp)
                                if (msg.isFromMe) {
                                    Text(if (msg.isDelivered) "✓✓" else "✓", fontSize = 11.sp, color = Color.White.copy(alpha = 0.85f))
                                }
                            }
                        }
                    }
                }
            }
        }

        Row(
            modifier = Modifier.fillMaxWidth().padding(10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            OutlinedTextField(
                value = input,
                onValueChange = { input = it },
                placeholder = { Text("Сообщение...") },
                modifier = Modifier.weight(1f),
                shape = RoundedCornerShape(24.dp),
                singleLine = true
            )
            Spacer(Modifier.width(8.dp))
            FilledIconButton(
                onClick = {
                    mesh.sendText(input, room.id, ttl)
                    input = ""
                },
                enabled = input.isNotBlank()
            ) {
                Icon(Icons.Default.Send, contentDescription = "Отправить")
            }
        }
    }
}

@Composable
fun CreateGroupDialog(mesh: BleMeshManager, onDismiss: () -> Unit, onCreated: (ChatRoom) -> Unit) {
    var title by remember { mutableStateOf("") }
    val selected = remember { mutableStateListOf<String>() }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Новая группа") },
        text = {
            Column {
                OutlinedTextField(value = title, onValueChange = { title = it }, label = { Text("Название группы") })
                Spacer(Modifier.height(10.dp))
                mesh.nearbyPeers.forEach { peer ->
                    val isChecked = selected.contains(peer.id)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.fillMaxWidth().clickable {
                            if (isChecked) selected.remove(peer.id) else selected.add(peer.id)
                        }.padding(vertical = 6.dp)
                    ) {
                        Checkbox(checked = isChecked, onCheckedChange = null)
                        Spacer(Modifier.width(8.dp))
                        Text("${peer.avatar} ${peer.name}")
                    }
                }
            }
        },
        confirmButton = {
            Button(
                onClick = {
                    val members = mesh.nearbyPeers.filter { selected.contains(it.id) }
                    onCreated(mesh.createGroup(title.ifBlank { "Локальная группа" }, members))
                },
                enabled = selected.isNotEmpty()
            ) { Text("Создать") }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Отмена") }
        }
    )
}

@Composable
fun SettingsTab(mesh: BleMeshManager) {
    var showEditProfile by remember { mutableStateOf(false) }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            Text("Настройки", fontSize = 28.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            IconButton(onClick = { showEditProfile = true }) {
                Icon(Icons.Default.Edit, contentDescription = "Редактировать профиль", tint = MaterialTheme.colorScheme.primary)
            }
        }

        Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface), shape = RoundedCornerShape(20.dp)) {
            Row(modifier = Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier.size(56.dp).clip(CircleShape).background(MaterialTheme.colorScheme.surfaceVariant),
                    contentAlignment = Alignment.Center
                ) {
                    Text(mesh.myAvatar.value, fontSize = 28.sp)
                }
                Spacer(Modifier.width(14.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(mesh.myName.value, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                    if (mesh.myUsername.value.isNotBlank()) {
                        Text("@${mesh.myUsername.value.trim().trimStart('@')}", fontSize = 13.sp, color = MaterialTheme.colorScheme.primary)
                    }
                    if (mesh.myBio.value.isNotBlank()) {
                        Text(mesh.myBio.value, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f))
                    }
                }
            }
        }

        Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface), shape = RoundedCornerShape(20.dp)) {
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("Тема Material You", fontWeight = FontWeight.SemiBold)
                        Text("Динамические цвета системы (Android 12+)", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                    }
                    Switch(checked = mesh.useMaterialYou.value, onCheckedChange = { mesh.setMaterialYou(it) })
                }
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                    Text("Звук уведомлений", modifier = Modifier.weight(1f))
                    Switch(checked = mesh.soundEnabled.value, onCheckedChange = { mesh.soundEnabled.value = it })
                }
                TextButton(onClick = { mesh.clearAllHistory() }) {
                    Text("Очистить всю историю чатов", color = TelegramColors.Destructive)
                }
                Text("Версия Pulse: 2.0.0", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.5f))
            }
        }
    }

    if (showEditProfile) {
        var name by remember { mutableStateOf(mesh.myName.value) }
        var username by remember { mutableStateOf(mesh.myUsername.value) }
        var bio by remember { mutableStateOf(mesh.myBio.value) }
        val avatars = listOf("🤖", "⚡️", "🦊", "🚀", "🎧", "👾", "🔥")
        val cleanUser = username.trim().trimStart('@').lowercase()
        val userValid = cleanUser.length >= 4 && cleanUser.matches(Regex("^[a-z0-9_]+$"))
        val globalTaken = UpdateChecker.globalTakenUsernames.contains(cleanUser)
        val localTaken = mesh.nearbyPeers.any { it.username.trim().trimStart('@').lowercase() == cleanUser }

        AlertDialog(
            onDismissRequest = { showEditProfile = false },
            title = { Text("Редактировать профиль") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Имя") }, singleLine = true)
                    OutlinedTextField(
                        value = username,
                        onValueChange = { username = it },
                        label = { Text("@юзернейм") },
                        supportingText = {
                            if (cleanUser.isNotEmpty()) {
                                when {
                                    !userValid -> Text("От 4 символов: латиница, цифры, _", color = Color(0xFFFFB74D))
                                    cleanUser == "pulse" -> Text("✗ @pulse закреплён за Pulse ✓", color = TelegramColors.Destructive)
                                    globalTaken || localTaken -> Text("✗ @$cleanUser уже занят", color = TelegramColors.Destructive)
                                    else -> Text("✓ @$cleanUser свободен", color = TelegramColors.OnlineGreen)
                                }
                            }
                        },
                        singleLine = true
                    )
                    OutlinedTextField(value = bio, onValueChange = { bio = it }, label = { Text("О себе") })
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        avatars.forEach { emoji ->
                            Box(
                                modifier = Modifier.size(34.dp).clip(CircleShape)
                                    .background(if (mesh.myAvatar.value == emoji) MaterialTheme.colorScheme.primary.copy(alpha = 0.35f) else MaterialTheme.colorScheme.surfaceVariant)
                                    .clickable { mesh.updateProfile(name, emoji, username, bio) },
                                contentAlignment = Alignment.Center
                            ) { Text(emoji, fontSize = 18.sp) }
                        }
                    }
                }
            },
            confirmButton = {
                val cleanCurrent = mesh.myUsername.value.trim().trimStart('@').lowercase()
                val canSave = cleanUser.isEmpty() || cleanUser == cleanCurrent || (userValid && cleanUser != "pulse" && !globalTaken && !localTaken)
                Button(
                    onClick = {
                        mesh.updateProfile(name, mesh.myAvatar.value, cleanUser, bio)
                        UpdateChecker.claimUsername(cleanUser, mesh.myId)
                        showEditProfile = false
                    },
                    enabled = canSave
                ) { Text("Сохранить") }
            },
            dismissButton = { TextButton(onClick = { showEditProfile = false }) { Text("Отмена") } }
        )
    }
}
