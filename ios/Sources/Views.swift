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

    var assetIcon: String {
        switch self {
        case .chats: return "TgTabChats"
        case .settings: return "TgTabSettings"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var auth: AuthManager
    @AppStorage("pulse_menu_style") private var menuStyleRaw: String = MenuStyleOption.liquidGlass.rawValue
    @AppStorage("pulse_color_scheme") private var colorSchemeRaw: String = "dark"
    @State private var selectedTab: AppTab = .chats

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
                    NavigationStack { ChatsView() }
                        .tabItem { Label(AppTab.chats.title, image: AppTab.chats.assetIcon) }
                        .tag(AppTab.chats)

                    NavigationStack { SettingsView(menuStyleRaw: $menuStyleRaw) }
                        .tabItem { Label(AppTab.settings.title, image: AppTab.settings.assetIcon) }
                        .tag(AppTab.settings)
                }
                .tint(.tgAccent)
            } else {
                VStack(spacing: 0) {
                    Group {
                        switch selectedTab {
                        case .chats: NavigationStack { ChatsView() }
                        case .settings: NavigationStack { SettingsView(menuStyleRaw: $menuStyleRaw) }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    VStack(spacing: 0) {
                        Rectangle().fill(Color.tgDividerDark).frame(height: 0.5)
                        HStack(spacing: 0) {
                            ForEach(AppTab.allCases, id: \.self) { tab in
                                Button { selectedTab = tab } label: {
                                    VStack(spacing: 4) {
                                        Image(tab.assetIcon).renderingMode(.template).resizable().scaledToFit().frame(width: 24, height: 24)
                                        Text(tab.title).font(.tgTabLabel)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.top, 9).padding(.bottom, 7)
                                    .foregroundColor(selectedTab == tab ? .tgAccent : .tgTextSecondaryDark)
                                }
                            }
                        }
                        .background(Color.tgSurface1Dark.ignoresSafeArea(edges: .bottom))
                    }
                }
            }
        }
        .onAppear {
            if !mesh.myUsername.isEmpty {
                mesh.onlineRelay.connect(username: mesh.myUsername)
            }
        }
        .preferredColorScheme(preferredScheme)
    }
}

// MARK: - Telegram Monogram Avatar & Colored Settings Icon

struct TgMonogramAvatar: View {
    let name: String
    var size: CGFloat = 54

    private var initials: String {
        let clean = name.trimmingCharacters(in: CharacterSet(charactersIn: "@ "))
        let parts = clean.split(separator: " ")
        if parts.count >= 2 { return String(parts[0].prefix(1) + parts[1].prefix(1)).uppercased() }
        return String(clean.prefix(2)).uppercased()
    }

    var body: some View {
        ZStack {
            Circle().fill(
                LinearGradient(
                    colors: [TgSenderColor.forSender(name).opacity(0.85), TgSenderColor.forSender(name)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            )
            Text(initials.isEmpty ? "P" : initials)
                .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
        }
        .frame(width: size, height: size)
    }
}

struct TgSettingsIcon: View {
    let systemName: String
    let color: Color

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: 29, height: 29)
            .background(color)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

// MARK: - 1. Chats View (Telegram iOS)

struct ChatsView: View {
    @EnvironmentObject var mesh: MeshManager
    @State private var searchQuery = ""
    @State private var openedRoom: ChatRoom?
    @State private var inspectedProfile: RemoteUserProfile?
    @State private var showCreateStory = false
    @State private var viewingStory: PulseStory?

    var body: some View {
        List {
            // Stories Row
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        Button { showCreateStory = true } label: {
                            VStack(spacing: 5) {
                                ZStack(alignment: .bottomTrailing) {
                                    TgMonogramAvatar(name: mesh.myName, size: 58)
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 20))
                                        .foregroundColor(.tgAccent)
                                        .background(Circle().fill(Color.tgCanvasDark))
                                }
                                Text("Моя история").font(.caption2).foregroundColor(.tgTextSecondaryDark)
                            }
                        }
                        ForEach(mesh.stories) { story in
                            Button { viewingStory = story } label: {
                                VStack(spacing: 5) {
                                    TgMonogramAvatar(name: story.authorName, size: 54)
                                        .padding(2.5)
                                        .overlay(
                                            Circle().strokeBorder(
                                                LinearGradient(colors: [.tgAccent, .tgBubbleOutgoingBot, .green], startPoint: .topLeading, endPoint: .bottomTrailing),
                                                lineWidth: 2.2
                                            )
                                        )
                                    Text(story.authorName).font(.caption2).foregroundColor(.tgTextPrimaryDark).lineLimit(1).frame(maxWidth: 62)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .listRowBackground(Color.tgCanvasDark)
            .listRowSeparator(.hidden)

            // Global VPS Search
            if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                Section("Глобальный поиск") {
                    if mesh.onlineRelay.searchResults.isEmpty {
                        Text("Пользователь не найден")
                            .font(.tgMessagePreview)
                            .foregroundColor(.tgTextSecondaryDark)
                    } else {
                        ForEach(mesh.onlineRelay.searchResults) { user in
                            HStack(spacing: 12) {
                                Button { inspectedProfile = user } label: {
                                    HStack(spacing: 12) {
                                        TgMonogramAvatar(name: user.display_name.isEmpty ? user.username : user.display_name, size: 48)
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 4) {
                                                Text(user.display_name.isEmpty ? user.username : user.display_name)
                                                    .font(.tgContactName).foregroundColor(.tgTextPrimaryDark)
                                                if user.verified {
                                                    Image(systemName: "checkmark.seal.fill").font(.caption).foregroundColor(.tgAccent)
                                                }
                                            }
                                            Text("@\(user.username)").font(.tgMessagePreview).foregroundColor(.tgAccentLight)
                                        }
                                    }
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

            // Chats List
            Section {
                if mesh.rooms.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "paperplane.circle.fill")
                            .font(.system(size: 48))
                            .foregroundColor(.tgAccent.opacity(0.8))
                        Text("Нет чатов")
                            .font(.tgContactName).foregroundColor(.tgTextPrimaryDark)
                        Text("Найдите пользователя по @юзернейму через поиск сверху")
                            .font(.tgMessagePreview).foregroundColor(.tgTextSecondaryDark)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                    .listRowBackground(Color.tgCanvasDark)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(mesh.rooms) { room in
                        Button { openedRoom = room } label: {
                            HStack(spacing: 12) {
                                TgMonogramAvatar(name: room.title, size: 54)
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(room.title).font(.tgContactName).foregroundColor(.tgTextPrimaryDark).lineLimit(1)
                                        Spacer()
                                        Text(room.lastMessageDate, style: .time).font(.tgTimestampList).foregroundColor(.tgTextSecondaryDark)
                                    }
                                    Text(room.lastMessageText).font(.tgMessagePreview).foregroundColor(.tgTextSecondaryDark).lineLimit(2)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowBackground(Color.tgCanvasDark)
                        .listRowInsets(EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14))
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
        .searchable(text: $searchQuery, prompt: "Поиск")
        .onChange(of: searchQuery) { mesh.onlineRelay.searchUsers(query: $0) }
        .sheet(isPresented: $showCreateStory) { CreateStorySheet() }
        .sheet(item: $inspectedProfile) { user in
            TelegramProfileView(
                name: user.display_name.isEmpty ? user.username : user.display_name,
                username: user.username,
                bio: user.bio,
                isVerified: user.verified,
                onMessage: {
                    inspectedProfile = nil
                    openedRoom = mesh.openOnlineChat(username: user.username)
                }
            )
        }
        .fullScreenCover(item: $viewingStory) { StoryViewerSheet(story: $0) }
        .navigationDestination(isPresented: Binding(get: { openedRoom != nil }, set: { if !$0 { openedRoom = nil } })) {
            if let room = openedRoom { ChatDetailView(room: room) }
        }
    }
}

// MARK: - 2. Telegram Chat Screen

struct ChatDetailView: View {
    @EnvironmentObject var mesh: MeshManager
    let room: ChatRoom

    @State private var inputText = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedTTL: TTLOption = .off
    @State private var showProfile = false

    var messages: [ChatMessage] { mesh.messagesByChat[room.id] ?? [] }

    var body: some View {
        ZStack {
            // Telegram Night Chat Canvas
            LinearGradient(
                colors: [Color(red: 0.055, green: 0.086, blue: 0.129), Color(red: 0.090, green: 0.129, blue: 0.169)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(messages) { msg in
                                TgMessageBubble(msg: msg)
                                    .id(msg.id)
                            }
                        }
                        .padding(.vertical, 14)
                        .padding(.horizontal, 8)
                    }
                    .onChange(of: messages.count) { _ in
                        if let last = messages.last {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }

                // Telegram Compose Bar
                VStack(spacing: 0) {
                    Rectangle().fill(Color.tgDividerDark).frame(height: 0.5)
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Image("TgAttach")
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 24, height: 24)
                                .foregroundColor(.tgTextSecondaryDark)
                        }
                        .onChange(of: selectedPhotoItem) { newItem in
                            Task {
                                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                    await MainActor.run { mesh.sendPhoto(data, in: room.id, ttl: selectedTTL) }
                                }
                            }
                        }

                        if mesh.voiceAndNotify.isRecording {
                            HStack(spacing: 10) {
                                Circle().fill(Color.tgDestructive).frame(width: 9, height: 9)
                                Text(String(format: "%d:%02d", mesh.voiceAndNotify.recordingSeconds / 60, mesh.voiceAndNotify.recordingSeconds % 60))
                                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.white)
                                Spacer()
                                Text("← Отмена").font(.caption).foregroundColor(.tgTextSecondaryDark)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Color.tgSurface2Dark)
                            .clipShape(Capsule())
                            .gesture(DragGesture(minimumDistance: 30).onEnded { if $0.translation.width < -35 { mesh.voiceAndNotify.cancelRecording() } })
                        } else {
                            TextField("Сообщение", text: $inputText, axis: .vertical)
                                .font(.system(size: 16))
                                .foregroundColor(.tgTextPrimaryDark)
                                .lineLimit(1...5)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(Color.tgSurface2Dark)
                                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }

                        if inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button {
                                mesh.voiceAndNotify.toggleRecording { data in
                                    mesh.sendVoice(data, in: room.id, ttl: selectedTTL)
                                }
                            } label: {
                                if mesh.voiceAndNotify.isRecording {
                                    Image(systemName: "stop.circle.fill")
                                        .font(.system(size: 24))
                                        .foregroundColor(.tgDestructive)
                                } else {
                                    Image("TgMic")
                                        .renderingMode(.template)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 24, height: 24)
                                        .foregroundColor(.tgTextSecondaryDark)
                                }
                            }
                        } else {
                            Button {
                                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                mesh.sendText(inputText, in: room.id, ttl: selectedTTL)
                                inputText = ""
                            } label: {
                                Image(systemName: "arrow.up.circle.fill")
                                    .font(.system(size: 30))
                                    .foregroundColor(.tgAccent)
                            }
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color.tgSurface1Dark)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button { showProfile = true } label: {
                    VStack(spacing: 1) {
                        Text(room.title).font(.tgNavTitle).foregroundColor(.tgTextPrimaryDark)
                        Text(mesh.onlineRelay.isConnected ? "в сети" : "обновление...")
                            .font(.system(size: 12))
                            .foregroundColor(mesh.onlineRelay.isConnected ? .tgAccentLight : .tgTextSecondaryDark)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showProfile = true } label: {
                    TgMonogramAvatar(name: room.title, size: 34)
                }
            }
        }
        .sheet(isPresented: $showProfile) {
            TelegramProfileView(
                name: room.title,
                username: room.title.trimmingCharacters(in: CharacterSet(charactersIn: "@")),
                bio: "Пользователь Pulse",
                isVerified: room.title.lowercased().contains("pulse_creator"),
                onMessage: { showProfile = false }
            )
        }
    }
}

struct TgMessageBubble: View {
    @EnvironmentObject var mesh: MeshManager
    let msg: ChatMessage

    var body: some View {
        HStack {
            if msg.isFromMe { Spacer(minLength: 64) }

            VStack(alignment: msg.isFromMe ? .trailing : .leading, spacing: 3) {
                if let data = msg.imageData, let uiImg = UIImage(data: data) {
                    Image(uiImage: uiImg).resizable().scaledToFill().frame(maxWidth: 230, maxHeight: 230).clipShape(RoundedRectangle(cornerRadius: 14))
                } else if let audio = msg.audioData {
                    Button { mesh.voiceAndNotify.playAudio(audio, messageId: msg.id) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: mesh.voiceAndNotify.playingMessageId == msg.id ? "stop.circle.fill" : "play.circle.fill").font(.system(size: 28)).foregroundColor(.white)
                            Text("Голосовое сообщение").font(.tgBubbleBody).foregroundColor(.white)
                        }
                    }
                } else {
                    Text(msg.text).font(.tgBubbleBody).foregroundColor(.white)
                }

                HStack(spacing: 3) {
                    Text(msg.timestamp, style: .time)
                        .font(.tgTimestampBubble)
                        .foregroundColor(.white.opacity(0.68))
                    if msg.isFromMe {
                        Text(msg.status == .delivered ? "✓✓" : "✓")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                    }
                }
            }
            .padding(.vertical, 8).padding(.horizontal, 12)
            .background(
                Group {
                    if msg.isFromMe {
                        UnevenRoundedRectangle(topLeadingRadius: 17, bottomLeadingRadius: 17, bottomTrailingRadius: 6, topTrailingRadius: 17)
                            .fill(Color(red: 0.169, green: 0.322, blue: 0.471)) // Telegram Night Outgoing #2B5278
                    } else {
                        UnevenRoundedRectangle(topLeadingRadius: 17, bottomLeadingRadius: 6, bottomTrailingRadius: 17, topTrailingRadius: 17)
                            .fill(Color(red: 0.094, green: 0.133, blue: 0.176)) // Telegram Night Incoming #18222D
                    }
                }
            )

            if !msg.isFromMe { Spacer(minLength: 64) }
        }
    }
}

// MARK: - 3. Telegram Profile Screen (1-to-1)

struct TelegramProfileView: View {
    @Environment(\.dismiss) var dismiss
    let name: String
    let username: String
    let bio: String
    let isVerified: Bool
    var onMessage: () -> Void
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                // Header Avatar + Name + 4 Action Buttons
                Section {
                    VStack(spacing: 12) {
                        TgMonogramAvatar(name: name, size: 96)
                        VStack(spacing: 4) {
                            HStack(spacing: 5) {
                                Text(name).font(.title2.bold()).foregroundColor(.tgTextPrimaryDark)
                                if isVerified {
                                    Image(systemName: "checkmark.seal.fill").foregroundColor(.tgAccent)
                                }
                            }
                            Text("в сети").font(.subheadline).foregroundColor(.tgAccentLight)
                        }

                        // 4 Telegram Profile Action Buttons (real Telegram iOS assets)
                        HStack(spacing: 10) {
                            tgActionButton(asset: "TgProfileMessage", title: "Чат", action: onMessage)
                            tgActionButton(asset: "TgProfileCall", title: "Звонок", action: {})
                            tgActionButton(asset: "TgProfileMute", title: "Звук", action: {})
                            tgActionButton(asset: "TgProfileMore", title: "Ещё", action: {})
                        }
                        .padding(.top, 6)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
                .listRowBackground(Color.clear)

                // Telegram Info Card (Username + Bio)
                Section {
                    if !username.isEmpty {
                        Button {
                            UIPasteboard.general.string = "@\(username)"
                            copied = true
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("@\(username)").font(.body).foregroundColor(.tgAccentLight)
                                Text(copied ? "Скопировано!" : "Имя пользователя").font(.caption).foregroundColor(.tgTextSecondaryDark)
                            }
                        }
                    }
                    if !bio.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(bio).font(.body).foregroundColor(.tgTextPrimaryDark)
                            Text("О себе").font(.caption).foregroundColor(.tgTextSecondaryDark)
                        }
                    }
                }
                .listRowBackground(Color.tgSurface1Dark)
            }
            .scrollContentBackground(.hidden)
            .background(Color.tgCanvasDark)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
        }
    }

    private func tgActionButton(asset: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(asset)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                Text(title).font(.caption2)
            }
            .foregroundColor(.tgAccentLight)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Color.tgSurface1Dark)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 4. Telegram Settings Screen (with Colored Icons & Centered Avatar)

struct SettingsView: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var auth: AuthManager
    @Binding var menuStyleRaw: String
    @AppStorage("pulse_color_scheme") private var colorSchemeRaw: String = "dark"
    @State private var showEditProfile = false

    var body: some View {
        List {
            // Centered Telegram Profile Header
            Section {
                VStack(spacing: 10) {
                    if let data = mesh.myAvatarPhotoData, let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().scaledToFill().frame(width: 88, height: 88).clipShape(Circle())
                    } else {
                        TgMonogramAvatar(name: mesh.myName, size: 88)
                    }
                    HStack(spacing: 5) {
                        Text(mesh.myName).font(.title2.bold()).foregroundColor(.tgTextPrimaryDark)
                        if mesh.myUsername.lowercased() == "pulse_creator" {
                            Image(systemName: "checkmark.seal.fill").foregroundColor(.tgAccent)
                        }
                    }
                    if !mesh.myUsername.isEmpty {
                        Text("@\(mesh.myUsername) • \(auth.email)")
                            .font(.subheadline)
                            .foregroundColor(.tgTextSecondaryDark)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .listRowBackground(Color.clear)

            Section {
                HStack(spacing: 12) {
                    TgSettingsIcon(systemName: "paintbrush.fill", color: .purple)
                    Picker("Тема", selection: $colorSchemeRaw) {
                        Text("Тёмная").tag("dark")
                        Text("Светлая").tag("light")
                        Text("Системная").tag("system")
                    }
                }
                HStack(spacing: 12) {
                    TgSettingsIcon(systemName: "rectangle.dock", color: .blue)
                    Picker("Меню", selection: $menuStyleRaw) {
                        ForEach(MenuStyleOption.allCases) { opt in Text(opt.title).tag(opt.rawValue) }
                    }
                }
                HStack(spacing: 12) {
                    TgSettingsIcon(systemName: "bell.badge.fill", color: .red)
                    Toggle("Звук уведомлений", isOn: $mesh.soundEnabled).tint(.tgAccent)
                }
                HStack(spacing: 12) {
                    TgSettingsIcon(systemName: "photo.fill", color: .orange)
                    Picker("Качество фото", selection: $mesh.photoQuality) {
                        Text("Эконом").tag(0); Text("Стандарт").tag(1); Text("Высокое").tag(2)
                    }
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("Облачный бэкап (Zero-Knowledge)") {
                Button {
                    if let data = mesh.exportHistoryData() { auth.uploadEncryptedBackup(historyData: data) }
                } label: {
                    HStack(spacing: 12) {
                        TgSettingsIcon(systemName: "icloud.and.arrow.up.fill", color: .tgAccent)
                        Text("Создать зашифрованный бэкап").foregroundColor(.tgTextPrimaryDark)
                    }
                }
                Button {
                    auth.restoreEncryptedBackup { mesh.importHistoryData($0) }
                } label: {
                    HStack(spacing: 12) {
                        TgSettingsIcon(systemName: "icloud.and.arrow.down.fill", color: .green)
                        Text("Восстановить из бэкапа").foregroundColor(.tgTextPrimaryDark)
                    }
                }
                if !auth.statusMessage.isEmpty {
                    Text(auth.statusMessage).font(.caption).foregroundColor(.tgAccentLight)
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section {
                Button(role: .destructive) { mesh.clearAllHistory() } label: {
                    HStack(spacing: 12) {
                        TgSettingsIcon(systemName: "trash.fill", color: .gray)
                        Text("Очистить историю чатов")
                    }
                }
                if auth.isAuthenticated {
                    Button(role: .destructive) { auth.logout() } label: {
                        HStack(spacing: 12) {
                            TgSettingsIcon(systemName: "rectangle.portrait.and.arrow.right", color: .red)
                            Text("Выйти из аккаунта")
                        }
                    }
                }
            }
            .listRowBackground(Color.tgSurface1Dark)
        }
        .scrollContentBackground(.hidden)
        .background(Color.tgCanvasDark)
        .navigationTitle("Настройки")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Изм.") { showEditProfile = true }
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

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 10) {
                        PhotosPicker(selection: $avatarPickerItem, matching: .images) {
                            if let data = mesh.myAvatarPhotoData, let img = UIImage(data: data) {
                                Image(uiImage: img).resizable().scaledToFill().frame(width: 84, height: 84).clipShape(Circle())
                            } else {
                                TgMonogramAvatar(name: draftName.isEmpty ? mesh.myName : draftName, size: 84)
                            }
                        }
                        .onChange(of: avatarPickerItem) { item in
                            Task { if let d = try? await item?.loadTransferable(type: Data.self) { await MainActor.run { mesh.myAvatarPhotoData = d } } }
                        }
                        Text("Выбрать фотографию").font(.subheadline).foregroundColor(.tgAccent)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .listRowBackground(Color.clear)

                Section("Имя и @юзернейм") {
                    TextField("Имя", text: $draftName)
                    TextField("@юзернейм", text: $draftUsername).foregroundColor(.tgAccentLight).textInputAutocapitalization(.never)
                }
                .listRowBackground(Color.tgSurface1Dark)

                Section("О себе") {
                    TextField("Немного о себе", text: $draftBio)
                }
                .listRowBackground(Color.tgSurface1Dark)
            }
            .scrollContentBackground(.hidden)
            .background(Color.tgCanvasDark)
            .navigationTitle("Профиль")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                draftName = mesh.myName; draftUsername = mesh.myUsername; draftBio = mesh.myBio
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        let clean = draftUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
                        mesh.myName = draftName; mesh.myUsername = clean; mesh.myBio = draftBio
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
                    TgMonogramAvatar(name: story.authorName, size: 38)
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
                    Image(systemName: "paperplane.circle.fill")
                        .font(.system(size: 72))
                        .foregroundStyle(LinearGradient(colors: [.tgBubbleOutgoingTop, .tgBubbleOutgoingBot], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .padding(.top, 32)
                    Text("Pulse").font(.tgLargeTitle).foregroundColor(.tgTextPrimaryDark)
                    Text("Быстрый и защищённый мессенджер").font(.subheadline).foregroundColor(.tgTextSecondaryDark)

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
                }
            }
            .background(Color.tgCanvasDark.ignoresSafeArea())
        }
    }
}
