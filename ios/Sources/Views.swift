import SwiftUI
import PhotosUI

enum AppTab: Int, CaseIterable {
    case chats, settings

    var title: String {
        switch self {
        case .chats: return "Чаты"
        case .settings: return "Настройки"
        }
    }

    var icon: String {
        switch self {
        case .chats: return "bubble.left.and.bubble.right.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var auth: AuthManager
    @StateObject var nfc = NFCManager()
    @AppStorage("pulse_menu_style") private var menuStyleRaw: String = MenuStyleOption.liquidGlass.rawValue
    @AppStorage("pulse_color_scheme") private var colorSchemeRaw: String = "system"
    @State private var selectedTab: AppTab = .chats
    @State private var showCreateGroup = false

    private var preferredScheme: ColorScheme? {
        switch colorSchemeRaw {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    private var menuStyle: MenuStyleOption {
        MenuStyleOption(rawValue: menuStyleRaw) ?? .liquidGlass
    }

    var body: some View {
        Group {
            if menuStyle == .liquidGlass {
                TabView(selection: $selectedTab) {
                    NavigationStack {
                        ChatsView(onCreateGroup: { showCreateGroup = true })
                    }
                    .tabItem { Label(AppTab.chats.title, systemImage: AppTab.chats.icon) }
                    .tag(AppTab.chats)

                    NavigationStack {
                        SettingsView(menuStyleRaw: $menuStyleRaw)
                    }
                    .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.icon) }
                    .tag(AppTab.settings)
                }
                .tint(.tgAccent)
            } else {
                VStack(spacing: 0) {
                    Group {
                        switch selectedTab {
                        case .chats: NavigationStack { ChatsView(onCreateGroup: { showCreateGroup = true }) }
                        case .settings: NavigationStack { SettingsView(menuStyleRaw: $menuStyleRaw) }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    HStack(spacing: 0) {
                        ForEach(AppTab.allCases, id: \.self) { tab in
                            Button {
                                selectedTab = tab
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: tab.icon).font(.system(size: 20))
                                    Text(tab.title).font(.tgTabLabel)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.top, 10)
                                .padding(.bottom, 8)
                                .foregroundColor(selectedTab == tab ? Color(red: 0.31, green: 0.525, blue: 1.0) : .tgTextSecondaryDark)
                            }
                        }
                    }
                    .background(Color(red: 0.078, green: 0.094, blue: 0.133).ignoresSafeArea(edges: .bottom))
                }
            }
        }
        .sheet(isPresented: $showCreateGroup) {
            CreateGroupSheet { _ in }
        }
        .onAppear {
            nfc.onPeerScanned = { id, name, avatar in
                mesh.addNFCPeer(id: id, name: name, avatar: avatar)
            }
            if !mesh.myUsername.isEmpty {
                mesh.onlineRelay.connect(username: mesh.myUsername)
            }
        }
        .preferredColorScheme(preferredScheme)
    }
}

// MARK: - 1. Chats Tab (Telegram DESIGN-swiftui.md)

struct ChatsView: View {
    @EnvironmentObject var mesh: MeshManager
    var onCreateGroup: () -> Void
    @State private var searchQuery = ""
    @State private var openedRoom: ChatRoom?
    @State private var showCreateStory = false
    @State private var viewingStory: PulseStory?

    private var globalRoom: ChatRoom {
        ChatRoom(id: "global", title: "Общий эфир", avatar: "📡", isGroup: true, memberIds: [], lastMessageText: "Локальный Bluetooth-эфир рядом", lastMessageDate: Date(), supportsPhotos: true)
    }

    var body: some View {
        List {
            // Stories strip
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        Button { showCreateStory = true } label: {
                            VStack(spacing: 4) {
                                ZStack(alignment: .bottomTrailing) {
                                    TgMonogramAvatar(name: mesh.myName, size: 56)
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 19))
                                        .foregroundColor(.tgAccent)
                                        .background(Circle().fill(Color.tgCanvasDark))
                                }
                                Text("История").font(.caption2).foregroundColor(.tgTextSecondaryDark)
                            }
                        }

                        ForEach(mesh.stories) { story in
                            Button { viewingStory = story } label: {
                                VStack(spacing: 4) {
                                    TgMonogramAvatar(name: story.authorName, size: 52)
                                        .padding(2.5)
                                        .overlay(
                                            Circle().strokeBorder(
                                                LinearGradient(colors: [.tgBubbleOutgoingTop, .tgBubbleOutgoingBot, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                                                lineWidth: 2.2
                                            )
                                        )
                                    Text(story.authorName).font(.caption2).foregroundColor(.tgTextPrimaryDark).lineLimit(1).frame(maxWidth: 60)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listRowBackground(Color.tgCanvasDark)

            // Global VPS Search Results
            if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                Section("Глобальный поиск (VPS)") {
                    if mesh.onlineRelay.searchResults.isEmpty {
                        Text("Никого не найдено")
                            .font(.tgMessagePreview)
                            .foregroundColor(.tgTextSecondaryDark)
                    } else {
                        ForEach(mesh.onlineRelay.searchResults) { user in
                            HStack(spacing: 12) {
                                TgMonogramAvatar(name: user.display_name.isEmpty ? user.username : user.display_name, size: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 4) {
                                        Text(user.display_name.isEmpty ? user.username : user.display_name)
                                            .font(.tgContactName)
                                            .foregroundColor(.tgTextPrimaryDark)
                                        if user.verified {
                                            Image(systemName: "checkmark.seal.fill").font(.caption).foregroundColor(.tgAccent)
                                        }
                                    }
                                    Text("@\(user.username)")
                                        .font(.tgMessagePreview)
                                        .foregroundColor(.tgAccentLight)
                                }
                                Spacer()
                                Button("Написать") {
                                    openedRoom = mesh.openOnlineChat(username: user.username)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.tgAccent)
                                .controlSize(.small)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                .listRowBackground(Color.tgSurface1Dark)
            }

            // Active Online Chats
            Section {
                if mesh.rooms.isEmpty {
                    VStack(spacing: 8) {
                        Text("Пока нет чатов")
                            .font(.tgContactName)
                            .foregroundColor(.tgTextPrimaryDark)
                        Text("Найди собеседника по @юзернейму через поиск сверху")
                            .font(.tgMessagePreview)
                            .foregroundColor(.tgTextSecondaryDark)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .listRowBackground(Color.tgCanvasDark)
                } else {
                    ForEach(mesh.rooms) { room in
                        Button { openedRoom = room } label: {
                            TgChatListRow(avatar: room.avatar, name: room.title, preview: room.lastMessageText, timestamp: room.lastMessageDate, isPinned: false)
                        }
                        .listRowBackground(Color.tgCanvasDark)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) { mesh.deleteRoom(chatId: room.id) } label: {
                                Label("Удалить", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.tgCanvasDark)
        .navigationTitle("Чаты")
        .searchable(text: $searchQuery, prompt: "Поиск по @юзернейму")
        .onChange(of: searchQuery) { q in
            mesh.onlineRelay.searchUsers(query: q)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onCreateGroup) {
                    Image(systemName: "square.and.pencil")
                }
            }
        }
        .sheet(isPresented: $showCreateStory) { CreateStorySheet() }
        .fullScreenCover(item: $viewingStory) { StoryViewerSheet(story: $0) }
        .navigationDestination(isPresented: Binding(get: { openedRoom != nil }, set: { if !$0 { openedRoom = nil } })) {
            if let room = openedRoom { ChatDetailView(room: room) }
        }
    }
}

struct TgMonogramAvatar: View {
    let name: String
    var size: CGFloat = 54

    private var initials: String {
        let parts = name.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).split(separator: " ")
        if parts.count >= 2 {
            return String(parts[0].prefix(1) + parts[1].prefix(1)).uppercased()
        }
        return String(name.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).prefix(2)).uppercased()
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [TgSenderColor.forSender(name).opacity(0.85), TgSenderColor.forSender(name)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text(initials.isEmpty ? "P" : initials)
                .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
        }
        .frame(width: size, height: size)
    }
}

struct TgChatListRow: View {
    let avatar: String
    let name: String
    let preview: String
    let timestamp: Date
    let isPinned: Bool

    var body: some View {
        HStack(spacing: 12) {
            TgMonogramAvatar(name: name, size: 54)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(name).font(.tgContactName).foregroundColor(.tgTextPrimaryDark).lineLimit(1)
                    Spacer()
                    Text(timestamp, style: .time).font(.tgTimestampList).foregroundColor(.tgTextSecondaryDark)
                }
                HStack {
                    Text(preview).font(.tgMessagePreview).foregroundColor(.tgTextSecondaryDark).lineLimit(1)
                    Spacer()
                    if isPinned {
                        Image(systemName: "pin.fill").font(.system(size: 11)).foregroundColor(.tgTextSecondaryDark)
                    }
                }
            }
        }
        .frame(height: 64)
    }
}

// MARK: - 2. Nearby Tab (Bluetooth / Multipeer / NFC)

struct NearbyView: View {
    @EnvironmentObject var mesh: MeshManager
    @ObservedObject var nfc: NFCManager
    var onCreateGroup: () -> Void
    @State private var openedRoom: ChatRoom?

    private var pulsePeers: [PeerDevice] { mesh.nearbyPeers.filter { $0.hasPulseApp } }
    private var otherPeers: [PeerDevice] { mesh.nearbyPeers.filter { !$0.hasPulseApp } }

    var body: some View {
        List {
            Section {
                Button { nfc.startScan() } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "wave.3.right.circle.fill").font(.system(size: 28)).foregroundColor(.tgAccent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Добавить по NFC").font(.tgContactName).foregroundColor(.tgAccent)
                            Text(nfc.lastStatus.isEmpty ? "Поднеси телефон к устройству Pulse" : nfc.lastStatus)
                                .font(.tgMessagePreview).foregroundColor(.tgTextSecondaryDark)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("С приложением Pulse (\(pulsePeers.count))") {
                if pulsePeers.isEmpty {
                    Text("Ищем устройства по Multipeer и BLE...").font(.tgMessagePreview).foregroundColor(.tgTextSecondaryDark)
                } else {
                    ForEach(pulsePeers) { peer in
                        Button { openedRoom = mesh.openDirectChat(with: peer) } label: {
                            HStack(spacing: 12) {
                                ZStack(alignment: .bottomTrailing) {
                                    Text(peer.avatar).font(.system(size: 24)).frame(width: 46, height: 46).background(Color.tgSurface2Dark).clipShape(Circle())
                                    if peer.isConnected {
                                        Circle().fill(Color.tgOnlineGreen).frame(width: 12, height: 12).overlay(Circle().stroke(Color.tgSurface1Dark, lineWidth: 2))
                                    }
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(peer.name).font(.tgContactName).foregroundColor(.tgTextPrimaryDark)
                                    Text("🔒 \(peer.transport.rawValue)").font(.caption).foregroundColor(.tgAccentLight)
                                }
                                Spacer()
                            }
                        }
                    }
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            if !otherPeers.isEmpty {
                Section("Другие Bluetooth рядом (\(otherPeers.count))") {
                    ForEach(otherPeers) { peer in
                        HStack(spacing: 12) {
                            Text(peer.avatar).font(.system(size: 20)).frame(width: 40, height: 40).background(Color.tgSurface2Dark.opacity(0.6)).clipShape(Circle())
                            VStack(alignment: .leading) {
                                Text(peer.name).font(.tgMessagePreview).foregroundColor(.tgTextSecondaryDark)
                                Text("Нет Pulse").font(.caption2).foregroundColor(.tgTextSecondaryDark.opacity(0.7))
                            }
                        }
                    }
                }
                .listRowBackground(Color.tgSurface1Dark)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.tgCanvasDark)
        .navigationTitle("Рядом")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onCreateGroup) { Image(systemName: "person.2.badge.plus") }
            }
        }
        .navigationDestination(isPresented: Binding(get: { openedRoom != nil }, set: { if !$0 { openedRoom = nil } })) {
            if let room = openedRoom { ChatDetailView(room: room) }
        }
    }
}

// MARK: - 3. Chat Detail View (Telegram DESIGN-swiftui.md)

struct ChatDetailView: View {
    @EnvironmentObject var mesh: MeshManager
    let room: ChatRoom

    @State private var inputText = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedTTL: TTLOption = .off
    @State private var inspectedPeer: PeerDevice?

    var messages: [ChatMessage] { mesh.messagesByChat[room.id] ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(messages) { msg in
                            MessageBubble(msg: msg) {
                                inspectedPeer = mesh.nearbyPeers.first(where: { $0.id == msg.senderId })
                                    ?? PeerDevice(id: msg.senderId, name: msg.senderName, username: msg.senderName, bio: "", avatar: "💬", transport: .ble, isConnected: false, lastSeen: msg.timestamp)
                            }
                            .id(msg.id)
                        }
                    }
                    .padding(.vertical, 16)
                    .padding(.horizontal, 6)
                }
                .onChange(of: messages.count) { _ in
                    if let last = messages.last {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            // Telegram Compose Bar
            VStack(spacing: 0) {
                Rectangle().fill(Color.tgDividerDark).frame(height: 0.5)
                HStack(spacing: 12) {
                    if room.supportsPhotos {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Image(systemName: "paperclip")
                                .font(.system(size: 21))
                                .foregroundColor(.tgTextSecondaryDark)
                                .rotationEffect(.degrees(45))
                        }
                        .onChange(of: selectedPhotoItem) { newItem in
                            Task {
                                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                    await MainActor.run { mesh.sendPhoto(data, in: room.id, ttl: selectedTTL) }
                                }
                            }
                        }
                    }

                    if mesh.voiceAndNotify.isRecording {
                        HStack(spacing: 10) {
                            Circle().fill(Color.tgDestructive).frame(width: 10, height: 10)
                            Text(String(format: "%d:%02d", mesh.voiceAndNotify.recordingSeconds / 60, mesh.voiceAndNotify.recordingSeconds % 60))
                                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                .foregroundColor(.tgTextPrimaryDark)
                            Spacer()
                            Text("← Свайп для отмены").font(.caption).foregroundColor(.tgTextSecondaryDark)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Color.tgSurface2Dark)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .gesture(DragGesture(minimumDistance: 35).onEnded { if $0.translation.width < -40 { mesh.voiceAndNotify.cancelRecording() } })
                    } else {
                        TextField("Сообщение", text: $inputText, axis: .vertical)
                            .font(.system(size: 16))
                            .foregroundColor(.tgTextPrimaryDark)
                            .lineLimit(1...5)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Color.tgSurface2Dark)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                    }

                    if inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            mesh.voiceAndNotify.toggleRecording { data in
                                mesh.sendVoice(data, in: room.id, ttl: selectedTTL)
                            }
                        } label: {
                            Image(systemName: mesh.voiceAndNotify.isRecording ? "stop.circle.fill" : "mic.fill")
                                .font(.system(size: 22))
                                .foregroundColor(mesh.voiceAndNotify.isRecording ? .tgDestructive : .tgAccent)
                        }
                    } else {
                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            mesh.sendText(inputText, in: room.id, ttl: selectedTTL)
                            inputText = ""
                        } label: {
                            Image(systemName: "paperplane.fill").font(.system(size: 21)).foregroundColor(.tgAccent)
                        }
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.tgSurface1Dark)
            }
        }
        .background(Color.tgCanvasDark)
        .navigationTitle(mesh.crypto.fingerprint(for: room.id).map { "\(room.title) \($0)" } ?? room.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $inspectedPeer) { PeerProfileSheet(peer: $0) }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    ForEach(TTLOption.allCases) { opt in
                        Button { selectedTTL = opt } label: {
                            Label("Таймер: \(opt.label)", systemImage: selectedTTL == opt ? "checkmark" : "timer")
                        }
                    }
                } label: {
                    Image(systemName: selectedTTL == .off ? "timer" : "timer.circle.fill")
                        .foregroundColor(selectedTTL == .off ? .tgTextSecondaryDark : .orange)
                }
                Button { mesh.clearChat(chatId: room.id) } label: {
                    Image(systemName: "trash").foregroundColor(.tgDestructive)
                }
            }
        }
    }
}

struct MessageBubble: View {
    @EnvironmentObject var mesh: MeshManager
    let msg: ChatMessage
    var onTapSender: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            if msg.isFromMe {
                Spacer(minLength: 64)
            } else {
                Button { onTapSender?() } label: {
                    TgMonogramAvatar(name: msg.senderName, size: 30)
                }
            }

            VStack(alignment: msg.isFromMe ? .trailing : .leading, spacing: 3) {
                if !msg.isFromMe {
                    Button { onTapSender?() } label: {
                        Text(msg.senderName).font(.tgGroupSender).foregroundColor(TgSenderColor.forSender(msg.senderId))
                    }
                }
                if let data = msg.imageData, let uiImg = UIImage(data: data) {
                    Image(uiImage: uiImg).resizable().scaledToFill().frame(maxWidth: 220, maxHeight: 220).clipShape(RoundedRectangle(cornerRadius: 14))
                } else if let audio = msg.audioData {
                    Button { mesh.voiceAndNotify.playAudio(audio, messageId: msg.id) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: mesh.voiceAndNotify.playingMessageId == msg.id ? "stop.circle.fill" : "play.circle.fill").font(.system(size: 26)).foregroundColor(.white)
                            Text("Голосовое").font(.tgBubbleBody).foregroundColor(.white)
                        }
                    }
                } else {
                    Text(msg.text).font(.tgBubbleBody).foregroundColor(.tgTextPrimaryDark)
                }

                HStack(spacing: 3) {
                    if msg.ttlSeconds > 0 { Image(systemName: "flame.fill").font(.system(size: 9)).foregroundColor(.orange) }
                    Text(msg.timestamp, style: .time).font(.tgTimestampBubble).foregroundColor(msg.isFromMe ? .white.opacity(0.75) : .tgTextSecondaryDark)
                    if msg.isFromMe {
                        Text(msg.status == .delivered ? "✓✓" : "✓").font(.system(size: 11, weight: .semibold)).foregroundColor(.white.opacity(0.9))
                    }
                }
            }
            .padding(.vertical, 8).padding(.horizontal, 12)
            .background(
                Group {
                    if msg.isFromMe {
                        UnevenRoundedRectangle(topLeadingRadius: 17, bottomLeadingRadius: 17, bottomTrailingRadius: 6, topTrailingRadius: 17)
                            .fill(LinearGradient(colors: [.tgBubbleOutgoingTop, .tgBubbleOutgoingBot], startPoint: .top, endPoint: .bottom))
                    } else {
                        UnevenRoundedRectangle(topLeadingRadius: 17, bottomLeadingRadius: 6, bottomTrailingRadius: 17, topTrailingRadius: 17)
                            .fill(Color.tgBubbleIncomingDark)
                    }
                }
            )

            if !msg.isFromMe { Spacer(minLength: 64) }
        }
        .padding(.horizontal, 10)
    }
}

// MARK: - 4. Settings, Edit Profile, Auth & Modals

struct SettingsView: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var updater: UpdateChecker
    @EnvironmentObject var auth: AuthManager
    @Binding var menuStyleRaw: String
    @AppStorage("pulse_color_scheme") private var colorSchemeRaw: String = "system"
    @State private var showEditProfile = false

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    if let data = mesh.myAvatarPhotoData, let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().scaledToFill().frame(width: 64, height: 64).clipShape(Circle())
                    } else {
                        TgMonogramAvatar(name: mesh.myName, size: 64)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(mesh.myName).font(.title3.bold()).foregroundColor(.tgTextPrimaryDark)
                        if !mesh.myUsername.isEmpty {
                            HStack(spacing: 4) {
                                Text("@\(mesh.myUsername)").font(.subheadline).foregroundColor(.tgAccentLight)
                                if mesh.myUsername.lowercased() == "pulse_creator" {
                                    Image(systemName: "checkmark.seal.fill").font(.caption).foregroundColor(.tgAccent)
                                }
                            }
                        }
                        if !mesh.myBio.isEmpty {
                            Text(mesh.myBio).font(.caption).foregroundColor(.tgTextSecondaryDark).lineLimit(2)
                        }
                    }
                    Spacer()
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("Оформление и медиа") {
                Picker("Тема", selection: $colorSchemeRaw) {
                    Text("Системная").tag("system")
                    Text("Светлая").tag("light")
                    Text("Тёмная").tag("dark")
                }
                Picker("Тип меню", selection: $menuStyleRaw) {
                    ForEach(MenuStyleOption.allCases) { opt in Text(opt.title).tag(opt.rawValue) }
                }
                Toggle("Звук уведомлений", isOn: $mesh.soundEnabled).tint(.tgAccent)
                Toggle("Вибрация", isOn: $mesh.hapticsEnabled).tint(.tgAccent)
                Picker("Качество фото", selection: $mesh.photoQuality) {
                    Text("Эконом (BLE)").tag(0)
                    Text("Стандарт").tag(1)
                    Text("Высокое").tag(2)
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("Облачный бэкап (Zero-Knowledge)") {
                Button("Создать зашифрованный бэкап") {
                    if let data = mesh.exportHistoryData() { auth.uploadEncryptedBackup(historyData: data) }
                }
                .foregroundColor(.tgAccent)
                Button("Восстановить из бэкапа") {
                    auth.restoreEncryptedBackup { mesh.importHistoryData($0) }
                }
                .foregroundColor(.tgAccentLight)
                if !auth.statusMessage.isEmpty {
                    Text(auth.statusMessage).font(.caption).foregroundColor(.tgTextSecondaryDark)
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("Аккаунт и связь") {
                Toggle("Видимость по Bluetooth", isOn: $mesh.isDiscoverable).tint(.tgAccent)
                Picker("Самоуничтожение", selection: $mesh.defaultTTL) {
                    ForEach(TTLOption.allCases) { opt in Text(opt.label).tag(opt) }
                }
                Button("Очистить всю историю", role: .destructive) { mesh.clearAllHistory() }
                if auth.isAuthenticated {
                    Button("Выйти (\(auth.email))", role: .destructive) { auth.logout() }
                } else {
                    Button("Войти / Регистрация") { auth.isOfflineGuest = false }.foregroundColor(.tgAccent)
                }
                HStack {
                    Text("Версия Pulse")
                    Spacer()
                    Text("4.0.0").foregroundColor(.tgTextSecondaryDark)
                }
            }
            .listRowBackground(Color.tgSurface1Dark)
        }
        .scrollContentBackground(.hidden)
        .background(Color.tgCanvasDark)
        .navigationTitle("Настройки")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showEditProfile = true } label: { Image(systemName: "pencil") }
            }
        }
        .sheet(isPresented: $showEditProfile) { EditProfileSheet() }
    }
}

struct EditProfileSheet: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var auth: AuthManager
    @Environment(\.dismiss) var dismiss
    @State private var avatarPickerItem: PhotosPickerItem?
    @State private var draftName = ""
    @State private var draftUsername = ""
    @State private var draftBio = ""
    let avatars = ["⚡️", "🦊", "🚀", "🎧", "👾", "🌊", "🔥", "🌙"]

    var body: some View {
        NavigationStack {
            List {
                Section("Аватарка") {
                    HStack(spacing: 14) {
                        PhotosPicker(selection: $avatarPickerItem, matching: .images) {
                            if let data = mesh.myAvatarPhotoData, let img = UIImage(data: data) {
                                Image(uiImage: img).resizable().scaledToFill().frame(width: 64, height: 64).clipShape(Circle())
                            } else {
                                Text(mesh.myAvatar).font(.system(size: 32)).frame(width: 64, height: 64).background(Color.tgSurface2Dark).clipShape(Circle())
                            }
                        }
                        .onChange(of: avatarPickerItem) { item in
                            Task { if let d = try? await item?.loadTransferable(type: Data.self) { await MainActor.run { mesh.myAvatarPhotoData = d } } }
                        }
                        Text("Нажми, чтобы выбрать фото").font(.caption).foregroundColor(.tgTextSecondaryDark)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(avatars, id: \.self) { emoji in
                                Button { mesh.myAvatarPhotoData = nil; mesh.myAvatar = emoji } label: {
                                    Text(emoji).font(.title2).padding(8)
                                        .background(mesh.myAvatar == emoji && mesh.myAvatarPhotoData == nil ? Color.tgAccent.opacity(0.35) : Color.tgSurface2Dark)
                                        .clipShape(Circle())
                                }
                            }
                        }
                    }
                }
                .listRowBackground(Color.tgSurface1Dark)

                Section("Имя и @юзернейм (VPS)") {
                    TextField("Имя", text: $draftName)
                    TextField("@юзернейм", text: $draftUsername).foregroundColor(.tgAccentLight).textInputAutocapitalization(.never)
                }
                .listRowBackground(Color.tgSurface1Dark)

                Section("О себе") {
                    TextField("Описание", text: $draftBio)
                }
                .listRowBackground(Color.tgSurface1Dark)
            }
            .scrollContentBackground(.hidden)
            .background(Color.tgCanvasDark)
            .navigationTitle("Редактировать")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                draftName = mesh.myName
                draftUsername = mesh.myUsername
                draftBio = mesh.myBio
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        let clean = draftUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
                        mesh.myName = draftName
                        mesh.myUsername = clean
                        mesh.myBio = draftBio
                        auth.syncProfile(username: clean, displayName: draftName, bio: draftBio, avatar: mesh.myAvatar) { newTok in
                            mesh.onlineRelay.connect(username: clean, explicitToken: newTok)
                        }
                        dismiss()
                    }
                }
            }
        }
    }
}

struct PeerProfileSheet: View {
    @EnvironmentObject var mesh: MeshManager
    @Environment(\.dismiss) var dismiss
    let peer: PeerDevice

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 10) {
                        Text(peer.avatar).font(.system(size: 56)).frame(width: 96, height: 96).background(Color.tgSurface2Dark).clipShape(Circle())
                        Text(peer.name).font(.title2.bold()).foregroundColor(.tgTextPrimaryDark)
                        if !peer.username.isEmpty {
                            Text("@\(peer.username.trimmingCharacters(in: CharacterSet(charactersIn: "@")))").font(.subheadline).foregroundColor(.tgAccentLight)
                        }
                        if !peer.bio.isEmpty {
                            Text(peer.bio).font(.body).foregroundColor(.tgTextSecondaryDark).multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .listRowBackground(Color.tgSurface1Dark)
            }
            .scrollContentBackground(.hidden)
            .background(Color.tgCanvasDark)
            .navigationTitle("Профиль")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }
}

struct CreateGroupSheet: View {
    @EnvironmentObject var mesh: MeshManager
    @Environment(\.dismiss) var dismiss
    @State private var groupName = ""
    @State private var selectedIds: Set<String> = []
    var onCreated: (ChatRoom) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("Название") { TextField("Название группы", text: $groupName) }
                Section("Участники рядом") {
                    ForEach(mesh.nearbyPeers.filter { $0.hasPulseApp }) { peer in
                        Button {
                            if selectedIds.contains(peer.id) { selectedIds.remove(peer.id) } else { selectedIds.insert(peer.id) }
                        } label: {
                            HStack {
                                Text(peer.avatar); Text(peer.name).foregroundColor(.tgTextPrimaryDark); Spacer()
                                Image(systemName: selectedIds.contains(peer.id) ? "checkmark.circle.fill" : "circle").foregroundColor(selectedIds.contains(peer.id) ? .tgAccent : .tgTextSecondaryDark)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Новая группа")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Создать") {
                        let members = mesh.nearbyPeers.filter { selectedIds.contains($0.id) }
                        let room = mesh.createGroup(title: groupName.isEmpty ? "Локальная группа" : groupName, members: members)
                        dismiss(); onCreated(room)
                    }.disabled(selectedIds.isEmpty)
                }
            }
        }
    }
}

struct CreateStorySheet: View {
    @EnvironmentObject var mesh: MeshManager
    @Environment(\.dismiss) var dismiss
    @State private var storyText = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let data = photoData, let img = UIImage(data: data) {
                    Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 260).clipShape(RoundedRectangle(cornerRadius: 16))
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(photoData == nil ? "Выбрать фото" : "Заменить фото", systemImage: "photo.on.rectangle.angled").font(.headline).foregroundColor(.tgAccent)
                }
                .onChange(of: photoItem) { item in
                    Task { if let d = try? await item?.loadTransferable(type: Data.self) { await MainActor.run { photoData = d } } }
                }
                TextField("Текст истории...", text: $storyText, axis: .vertical).padding(14).background(Color.tgSurface1Dark).clipShape(RoundedRectangle(cornerRadius: 14)).padding(.horizontal)
                Spacer()
            }
            .padding(.top, 20).background(Color.tgCanvasDark)
            .navigationTitle("Новая история").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Опубликовать") { mesh.postStory(text: storyText, imageData: photoData); dismiss() }
                        .disabled(storyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && photoData == nil)
                }
            }
        }
    }
}

struct StoryViewerSheet: View {
    @Environment(\.dismiss) var dismiss
    let story: PulseStory

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.08, green: 0.14, blue: 0.28), Color.black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            if let data = story.imageData, let img = UIImage(data: data) { Image(uiImage: img).resizable().scaledToFit().ignoresSafeArea() }
            VStack {
                HStack(spacing: 10) {
                    Text(story.authorAvatar).font(.title2).frame(width: 40, height: 40).background(Color.white.opacity(0.15)).clipShape(Circle())
                    VStack(alignment: .leading) {
                        Text(story.authorName).font(.headline).foregroundColor(.white)
                        Text(story.createdAt, style: .time).font(.caption).foregroundColor(.white.opacity(0.7))
                    }
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title2).foregroundColor(.white.opacity(0.85)) }
                }.padding()
                Spacer()
                if !story.text.isEmpty {
                    Text(story.text).font(.title3.weight(.medium)).foregroundColor(.white).multilineTextAlignment(.center)
                        .padding(16).background(Color.black.opacity(0.55)).clipShape(RoundedRectangle(cornerRadius: 16)).padding()
                }
            }
        }
    }
}

struct AuthView: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var auth: AuthManager
    @State private var isRegisterMode = true
    @State private var email = ""
    @State private var password = ""
    @State private var emailCode = ""
    @State private var username = ""
    @State private var displayName = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Image(systemName: "waveform.path.ecg.rectangle.fill")
                        .font(.system(size: 58))
                        .foregroundStyle(LinearGradient(colors: [.tgBubbleOutgoingTop, .tgBubbleOutgoingBot], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .padding(.top, 28)
                    Text("Pulse").font(.tgLargeTitle).foregroundColor(.tgTextPrimaryDark)
                    Text("Чистый минимализм • Онлайн + VPS").font(.subheadline).foregroundColor(.tgTextSecondaryDark)

                    Picker("", selection: $isRegisterMode) {
                        Text("Регистрация").tag(true)
                        Text("Вход").tag(false)
                    }
                    .pickerStyle(.segmented).padding(.horizontal)

                    VStack(spacing: 12) {
                        TextField("Email", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                            .padding(14).background(Color.tgSurface1Dark).clipShape(RoundedRectangle(cornerRadius: 14))
                        SecureField("Пароль (мин. 6 символов)", text: $password)
                            .padding(14).background(Color.tgSurface1Dark).clipShape(RoundedRectangle(cornerRadius: 14))

                        if isRegisterMode {
                            HStack(spacing: 8) {
                                TextField("Код с почты (6 цифр)", text: $emailCode).keyboardType(.numberPad)
                                    .padding(14).background(Color.tgSurface1Dark).clipShape(RoundedRectangle(cornerRadius: 14))
                                Button("Получить код") { auth.sendVerificationCode(email: email) }
                                    .buttonStyle(.borderedProminent).tint(.tgAccent).disabled(!email.contains("@") || auth.isLoading)
                            }
                            TextField("@юзернейм", text: $username).textInputAutocapitalization(.never)
                                .padding(14).background(Color.tgSurface1Dark).clipShape(RoundedRectangle(cornerRadius: 14))
                            TextField("Имя", text: $displayName)
                                .padding(14).background(Color.tgSurface1Dark).clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    .padding(.horizontal)

                    if !auth.statusMessage.isEmpty {
                        Text(auth.statusMessage).font(.caption).foregroundColor(.tgAccentLight).padding(.horizontal)
                    }

                    Button {
                        if isRegisterMode {
                            auth.register(email: email, password: password, code: emailCode, username: username, displayName: displayName.isEmpty ? username : displayName, publicKey: mesh.crypto.publicKeyBase64) { u, name, bio, av in
                                mesh.myUsername = u; mesh.myName = name; mesh.myBio = bio; mesh.myAvatar = av
                                mesh.onlineRelay.connect(username: u)
                            }
                        } else {
                            auth.login(email: email, password: password, publicKey: mesh.crypto.publicKeyBase64) { u, name, bio, av in
                                mesh.myUsername = u; mesh.myName = name; mesh.myBio = bio; mesh.myAvatar = av
                                mesh.onlineRelay.connect(username: u)
                            }
                        }
                    } label: {
                        Text(auth.isLoading ? "Подключение..." : (isRegisterMode ? "Создать аккаунт" : "Войти"))
                            .font(.headline).foregroundColor(.white).frame(maxWidth: .infinity).padding(15)
                            .background(Color.tgAccent).clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .disabled(auth.isLoading).padding(.horizontal)

                    Button("Продолжить офлайн (только Bluetooth)") { auth.continueOffline() }
                        .font(.subheadline).foregroundColor(.tgTextSecondaryDark).padding(.top, 6)
                }
            }
            .background(Color.tgCanvasDark.ignoresSafeArea())
        }
    }
}
