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

// MARK: - Telegram Monogram Avatar & Settings Square Icon

struct TgMonogramAvatar: View {
    let name: String
    var size: CGFloat = 60

    private static let gradients: [(Color, Color)] = [
        (Color(red: 0.35, green: 0.68, blue: 0.98), Color(red: 0.16, green: 0.45, blue: 0.85)),
        (Color(red: 0.98, green: 0.47, blue: 0.42), Color(red: 0.86, green: 0.24, blue: 0.24)),
        (Color(red: 0.33, green: 0.84, blue: 0.55), Color(red: 0.14, green: 0.65, blue: 0.36)),
        (Color(red: 0.69, green: 0.52, blue: 0.98), Color(red: 0.48, green: 0.30, blue: 0.85)),
        (Color(red: 0.99, green: 0.72, blue: 0.33), Color(red: 0.90, green: 0.48, blue: 0.14)),
        (Color(red: 0.32, green: 0.82, blue: 0.92), Color(red: 0.14, green: 0.58, blue: 0.76))
    ]

    private var initials: String {
        let cleaned = name.trimmingCharacters(in: CharacterSet(charactersIn: "@ "))
        let parts = cleaned.split(separator: " ")
        if parts.count >= 2, let a = parts[0].first, let b = parts[1].first {
            return "\(a)\(b)".uppercased()
        }
        return String(cleaned.prefix(1)).uppercased().isEmpty ? "P" : String(cleaned.prefix(1)).uppercased()
    }

    private var pair: (Color, Color) {
        let hash = abs(name.unicodeScalars.reduce(0) { $0 &* 31 &+ Int($1.value) })
        return Self.gradients[hash % Self.gradients.count]
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [pair.0, pair.1], startPoint: .top, endPoint: .bottom))
            Text(initials)
                .font(.system(size: size * 0.40, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
        }
        .frame(width: size, height: size)
    }
}

struct TgSettingsIcon: View {
    let systemName: String
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(color)
                .frame(width: 29, height: 29)
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
        }
    }
}

// MARK: - 1. Telegram iOS 26 Chats Screen (Edge-to-Edge OLED Black)

struct ChatsView: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var auth: AuthManager
    @State private var searchText = ""
    @State private var searchResults: [UserSearchResult] = []
    @State private var isSearching = false
    @State private var activeChatRoom: ChatRoom?
    @State private var selectedProfile: UserSearchResult?
    @State private var showSearchField = false

    private var visibleRooms: [ChatRoom] {
        mesh.rooms.filter { $0.id != "mesh-global" }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Telegram iOS 26 Floating Glass Header (matches photo_32)
            HStack(spacing: 10) {
                Button {
                    withAnimation(.snappy) { showSearchField.toggle() }
                } label: {
                    Text("Изм.")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .tgGlassPill()
                }

                Spacer()

                Text("Чаты")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        withAnimation(.snappy) { showSearchField = true }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                            .tgGlassCircle(size: 36)
                    }

                    Button {
                        withAnimation(.snappy) { showSearchField = true }
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.tgAccent, in: Circle())
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 10)
            .background(Color.tgCanvasDark)

            // Search bar (always accessible or toggled)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15))
                    .foregroundColor(.tgTextSecondaryDark)
                TextField("Поиск по @username", text: $searchText)
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                        searchResults = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.tgTextSecondaryDark)
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(Color.tgSurface1Dark, in: Capsule())
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
            .background(Color.tgCanvasDark)

            // Edge-to-edge Chat List (NO insetGrouped cards!)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                        // Global VPS Search Results
                        HStack {
                            Text("ГЛОБАЛЬНЫЙ ПОИСК")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.tgTextSecondaryDark)
                            Spacer()
                            if isSearching { ProgressView().scaleEffect(0.75) }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.tgSurface1Dark.opacity(0.6))

                        if searchResults.isEmpty && !isSearching {
                            Text("Никого не найдено")
                                .font(.subheadline)
                                .foregroundColor(.tgTextSecondaryDark)
                                .padding(.vertical, 24)
                        } else {
                            ForEach(searchResults) { user in
                                Button {
                                    selectedProfile = user
                                } label: {
                                    HStack(spacing: 12) {
                                        TgMonogramAvatar(name: user.display_name, size: 50)
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 4) {
                                                Text(user.display_name)
                                                    .font(.tgChatTitle)
                                                    .foregroundColor(.white)
                                                if user.username.lowercased() == "pulse_creator" {
                                                    Image(systemName: "checkmark.seal.fill")
                                                        .font(.caption)
                                                        .foregroundColor(.tgAccent)
                                                }
                                            }
                                            Text("@\(user.username)")
                                                .font(.subheadline)
                                                .foregroundColor(.tgAccentLight)
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Rectangle()
                                    .fill(Color.tgDividerDark)
                                    .frame(height: 0.33)
                                    .padding(.leading, 76)
                            }
                        }
                    } else if visibleRooms.isEmpty {
                        VStack(spacing: 14) {
                            Spacer().frame(height: 80)
                            Image("TgTabChats")
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 52, height: 52)
                                .foregroundColor(.tgTextSecondaryDark.opacity(0.45))
                            Text("Нет чатов")
                                .font(.title3.weight(.semibold))
                                .foregroundColor(.white)
                            Text("Введите @username в поиске выше,\nчтобы найти собеседника и начать переписку")
                                .font(.subheadline)
                                .foregroundColor(.tgTextSecondaryDark)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.horizontal, 32)
                    } else {
                        ForEach(visibleRooms) { room in
                            Button {
                                activeChatRoom = room
                            } label: {
                                TgChatListRow(room: room)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    mesh.rooms.removeAll { $0.id == room.id }
                                } label: {
                                    Label("Удалить чат", systemImage: "trash")
                                }
                            }

                            Rectangle()
                                .fill(Color.tgDividerDark)
                                .frame(height: 0.33)
                                .padding(.leading, 84)
                        }
                    }
                }
            }
            .background(Color.tgCanvasDark)
        }
        .background(Color.tgCanvasDark.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: searchText) { query in
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !q.isEmpty else { searchResults = []; return }
            isSearching = true
            Task {
                let res = await auth.searchUsers(query: q)
                await MainActor.run {
                    self.searchResults = res
                    self.isSearching = false
                }
            }
        }
        .sheet(item: $selectedProfile) { user in
            TelegramProfileView(
                name: user.display_name,
                username: user.username,
                bio: user.bio ?? "",
                isVerified: user.username.lowercased() == "pulse_creator",
                onMessage: {
                    let room = mesh.getOrCreateOnlineRoom(username: user.username, displayName: user.display_name)
                    selectedProfile = nil
                    searchText = ""
                    searchResults = []
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        activeChatRoom = room
                    }
                }
            )
        }
        .navigationDestination(isPresented: Binding(
            get: { activeChatRoom != nil },
            set: { if !$0 { activeChatRoom = nil } }
        )) {
            if let room = activeChatRoom {
                ChatDetailView(room: room)
            }
        }
    }
}

struct TgChatListRow: View {
    let room: ChatRoom

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            TgMonogramAvatar(name: room.title, size: 60)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(room.title)
                        .font(.tgChatTitle)
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    if let last = room.messages.last {
                        Text(last.timestamp, style: .time)
                            .font(.tgTimestampList)
                            .foregroundColor(.tgTextSecondaryDark)
                    }
                }

                HStack(alignment: .center) {
                    Text(room.messages.last?.text ?? "Нет сообщений")
                        .font(.tgChatPreview)
                        .foregroundColor(.tgTextSecondaryDark)
                        .lineLimit(2)
                    Spacer()
                    if room.unreadCount > 0 {
                        Text("\(room.unreadCount)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 7)
                            .frame(minWidth: 22, minHeight: 22)
                            .background(Color.tgAccent, in: Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.tgCanvasDark)
        .contentShape(Rectangle())
    }
}

// MARK: - 2. Telegram iOS 26 Chat Detail View (matches photo_7)

struct ChatDetailView: View {
    @EnvironmentObject var mesh: MeshManager
    @Environment(\.dismiss) var dismiss
    let room: ChatRoom
    @State private var inputText = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedTTL: Int = 0
    @State private var showProfile = false

    private var currentMessages: [ChatMessage] {
        mesh.rooms.first(where: { $0.id == room.id })?.messages ?? []
    }

    var body: some View {
        ZStack {
            // Pure OLED Black Chat Canvas (matches photo_7)
            Color.tgCanvasDark.ignoresSafeArea()

            VStack(spacing: 0) {
                // Floating Telegram iOS 26 Liquid Glass Header (Back pill | Title+Status pill | Avatar circle)
                HStack(spacing: 10) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .tgGlassCircle(size: 40)
                    }

                    Spacer()

                    Button { showProfile = true } label: {
                        VStack(spacing: 1) {
                            Text(room.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(mesh.onlineRelay.isConnected ? "в сети" : "обновление...")
                                .font(.system(size: 12))
                                .foregroundColor(mesh.onlineRelay.isConnected ? .tgAccentLight : .tgTextSecondaryDark)
                        }
                        .padding(.horizontal, 20)
                        .frame(height: 40)
                        .tgGlassPill()
                    }

                    Spacer()

                    Button { showProfile = true } label: {
                        TgMonogramAvatar(name: room.title, size: 40)
                            .overlay(Circle().stroke(Color.tgGlassStroke, lineWidth: 0.8))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 8)

                // Messages List
                ScrollViewReader { proxy in
                    ScrollView {
                        if currentMessages.isEmpty {
                            // Telegram Empty Chat Card (matches photo_7)
                            VStack(spacing: 8) {
                                Spacer().frame(height: 110)
                                VStack(spacing: 8) {
                                    Text("Сообщений пока нет...")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(.white)
                                    Text("Отправьте сообщение,\nчтобы начать переписку")
                                        .font(.system(size: 14))
                                        .foregroundColor(.tgTextSecondaryDark)
                                        .multilineTextAlignment(.center)
                                }
                                .padding(.horizontal, 28)
                                .padding(.vertical, 22)
                                .background(Color.tgSurface1Dark.opacity(0.9), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            }
                            .frame(maxWidth: .infinity)
                        } else {
                            LazyVStack(spacing: 4) {
                                ForEach(currentMessages) { msg in
                                    TgBubbleRow(msg: msg).id(msg.id)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                        }
                    }
                    .onChange(of: currentMessages.count) { _ in
                        if let last = currentMessages.last {
                            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                // Floating Telegram iOS 26 Compose Bar (Circle Attach | Glass Capsule | Circle Mic/Send — matches photo_7)
                HStack(alignment: .bottom, spacing: 8) {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Image("TgAttach")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 22, height: 22)
                            .foregroundColor(.white)
                            .tgGlassCircle(size: 40)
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
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .tgGlassPill()
                        .gesture(DragGesture(minimumDistance: 30).onEnded { if $0.translation.width < -35 { mesh.voiceAndNotify.cancelRecording() } })
                    } else {
                        TextField("Сообщение", text: $inputText, axis: .vertical)
                            .font(.system(size: 16))
                            .foregroundColor(.white)
                            .lineLimit(1...5)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .frame(minHeight: 40)
                            .tgGlassPill()
                    }

                    if inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            mesh.voiceAndNotify.toggleRecording { data in
                                mesh.sendVoice(data, in: room.id, ttl: selectedTTL)
                            }
                        } label: {
                            if mesh.voiceAndNotify.isRecording {
                                Image(systemName: "stop.fill")
                                    .font(.system(size: 16))
                                    .foregroundColor(.white)
                                    .frame(width: 40, height: 40)
                                    .background(Color.tgDestructive, in: Circle())
                            } else {
                                Image("TgMic")
                                    .renderingMode(.template)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 22, height: 22)
                                    .foregroundColor(.white)
                                    .tgGlassCircle(size: 40)
                            }
                        }
                    } else {
                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            mesh.sendText(inputText, in: room.id, ttl: selectedTTL)
                            inputText = ""
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.tgAccent, in: Circle())
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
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

struct TgBubbleRow: View {
    @EnvironmentObject var mesh: MeshManager
    let msg: ChatMessage

    var body: some View {
        HStack {
            if msg.isFromMe { Spacer(minLength: 60) }

            VStack(alignment: msg.isFromMe ? .trailing : .leading, spacing: 2) {
                if let data = msg.imageData, let uiImg = UIImage(data: data) {
                    Image(uiImage: uiImg).resizable().scaledToFill().frame(maxWidth: 240, maxHeight: 240).clipShape(RoundedRectangle(cornerRadius: 16))
                } else if let audio = msg.audioData {
                    Button { mesh.voiceAndNotify.playAudio(audio, messageId: msg.id) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: mesh.voiceAndNotify.playingMessageId == msg.id ? "stop.circle.fill" : "play.circle.fill").font(.system(size: 28)).foregroundColor(.white)
                            Text("Голосовое сообщение").font(.tgBubbleBody).foregroundColor(.white)
                        }
                    }
                } else {
                    HStack(alignment: .bottom, spacing: 6) {
                        Text(msg.text)
                            .font(.tgBubbleBody)
                            .foregroundColor(.white)
                        HStack(spacing: 2) {
                            Text(msg.timestamp, style: .time)
                                .font(.tgTimestampBubble)
                                .foregroundColor(.white.opacity(0.62))
                            if msg.isFromMe {
                                Text(msg.status == .delivered ? "✓✓" : "✓")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.88))
                            }
                        }
                        .offset(y: 2)
                    }
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(
                Group {
                    if msg.isFromMe {
                        UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 5, topTrailingRadius: 18)
                            .fill(Color.tgBubbleOutgoing)
                    } else {
                        UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 5, bottomTrailingRadius: 18, topTrailingRadius: 18)
                            .fill(Color.tgBubbleIncoming)
                    }
                }
            )

            if !msg.isFromMe { Spacer(minLength: 60) }
        }
    }
}

// MARK: - 3. Telegram iOS 26 Profile Screen (matches photo_6)

struct TelegramProfileView: View {
    @Environment(\.dismiss) var dismiss
    let name: String
    let username: String
    let bio: String
    let isVerified: Bool
    var onMessage: () -> Void
    @State private var copied = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.tgCanvasDark.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    // Centered 104pt Avatar + Name + Status
                    VStack(spacing: 8) {
                        TgMonogramAvatar(name: name, size: 104)
                        HStack(spacing: 5) {
                            Text(name)
                                .font(.system(size: 26, weight: .bold))
                                .foregroundColor(.white)
                            if isVerified {
                                Image(systemName: "checkmark.seal.fill")
                                    .foregroundColor(.tgAccent)
                            }
                        }
                        Text("в сети")
                            .font(.system(size: 14))
                            .foregroundColor(.tgTextSecondaryDark)
                    }
                    .padding(.top, 52)

                    // 5 Telegram iOS 26 Action Buttons (звонок, видео, звук, поиск, ещё — matches photo_6)
                    HStack(spacing: 8) {
                        tgProfileBtn(asset: "TgProfileCall", title: "звонок", action: {})
                        tgProfileBtn(system: "video.fill", title: "видео", action: {})
                        tgProfileBtn(asset: "TgProfileMute", title: "звук", action: {})
                        tgProfileBtn(asset: "TgProfileSearch", title: "поиск", action: {})
                        tgProfileBtn(asset: "TgProfileMore", title: "ещё", action: {})
                    }
                    .padding(.horizontal, 16)

                    // Rounded 26pt Info Card (matches photo_6)
                    VStack(spacing: 0) {
                        if !username.isEmpty {
                            Button {
                                UIPasteboard.general.string = "@\(username)"
                                copied = true
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(copied ? "скопировано!" : "имя пользователя")
                                        .font(.system(size: 13))
                                        .foregroundColor(.tgTextSecondaryDark)
                                    Text("@\(username)")
                                        .font(.system(size: 16))
                                        .foregroundColor(.tgAccentLight)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 12)
                            }
                            Divider().background(Color.tgDividerDark).padding(.leading, 18)
                        }

                        if !bio.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("о себе")
                                    .font(.system(size: 13))
                                    .foregroundColor(.tgTextSecondaryDark)
                                Text(bio)
                                    .font(.system(size: 16))
                                    .foregroundColor(.white)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            Divider().background(Color.tgDividerDark).padding(.leading, 18)
                        }

                        Button(action: onMessage) {
                            Text("Написать сообщение")
                                .font(.system(size: 16))
                                .foregroundColor(.tgAccentLight)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 14)
                        }
                    }
                    .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 32)
            }

            // Floating Top-Left Glass Back Button (matches photo_6)
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .tgGlassCircle(size: 40)
            }
            .padding(.leading, 16)
            .padding(.top, 14)
        }
    }

    private func tgProfileBtn(asset: String? = nil, system: String? = nil, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                if let asset = asset {
                    Image(asset)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 22, height: 22)
                } else if let system = system {
                    Image(systemName: system)
                        .font(.system(size: 19, weight: .medium))
                }
                Text(title)
                    .font(.system(size: 11))
            }
            .foregroundColor(.tgAccentLight)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 4. Telegram iOS 26 Settings Screen (matches photo_25)

struct SettingsView: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var auth: AuthManager
    @Binding var menuStyleRaw: String
    @AppStorage("pulse_color_scheme") private var colorSchemeRaw: String = "dark"
    @State private var showEditProfile = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.tgCanvasDark.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    // Top Bar: QR (left) | Изм. (right) — matches photo_25
                    HStack {
                        Button {} label: {
                            Image(systemName: "qrcode")
                                .font(.system(size: 17))
                                .foregroundColor(.white)
                                .tgGlassCircle(size: 38)
                        }
                        Spacer()
                        Button { showEditProfile = true } label: {
                            Text("Изм.")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                                .padding(.horizontal, 16)
                                .frame(height: 38)
                                .tgGlassPill()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)

                    // Centered 96pt Avatar + Name + @username • email (matches photo_25)
                    VStack(spacing: 8) {
                        if let data = mesh.myAvatarPhotoData, let img = UIImage(data: data) {
                            Image(uiImage: img).resizable().scaledToFill().frame(width: 96, height: 96).clipShape(Circle())
                        } else {
                            TgMonogramAvatar(name: mesh.myName, size: 96)
                        }
                        HStack(spacing: 5) {
                            Text(mesh.myName)
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.white)
                            if mesh.myUsername.lowercased() == "pulse_creator" {
                                Image(systemName: "checkmark.seal.fill").foregroundColor(.tgAccent)
                            }
                        }
                        if !mesh.myUsername.isEmpty {
                            Text("@\(mesh.myUsername) • \(auth.email)")
                                .font(.system(size: 14))
                                .foregroundColor(.tgTextSecondaryDark)
                        }
                    }
                    .padding(.bottom, 4)

                    // Card 1: Изменить фотографию / профиль (26pt radius — matches photo_25)
                    Button { showEditProfile = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "camera.badge.ellipsis")
                                .font(.system(size: 20))
                                .foregroundColor(.tgAccentLight)
                                .frame(width: 29)
                            Text("Изменить фотографию и профиль")
                                .font(.system(size: 16))
                                .foregroundColor(.tgAccentLight)
                            Spacer()
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)

                    // Card 2: Мой профиль (matches photo_25)
                    Button { showEditProfile = true } label: {
                        HStack(spacing: 14) {
                            TgSettingsIcon(systemName: "person.crop.circle.fill", color: .red)
                            Text("Мой профиль")
                                .font(.system(size: 16))
                                .foregroundColor(.white)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.tgTextSecondaryDark.opacity(0.6))
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)

                    // Card 3: Оформление и Меню
                    VStack(spacing: 0) {
                        HStack(spacing: 14) {
                            TgSettingsIcon(systemName: "paintbrush.fill", color: .purple)
                            Text("Тема").font(.system(size: 16)).foregroundColor(.white)
                            Spacer()
                            Picker("", selection: $colorSchemeRaw) {
                                Text("Тёмная").tag("dark")
                                Text("Светлая").tag("light")
                                Text("Системная").tag("system")
                            }
                            .tint(.tgTextSecondaryDark)
                        }
                        .padding(.horizontal, 18).padding(.vertical, 10)

                        Divider().background(Color.tgDividerDark).padding(.leading, 60)

                        HStack(spacing: 14) {
                            TgSettingsIcon(systemName: "rectangle.dock", color: .tgAccent)
                            Text("Меню").font(.system(size: 16)).foregroundColor(.white)
                            Spacer()
                            Picker("", selection: $menuStyleRaw) {
                                ForEach(MenuStyleOption.allCases) { opt in Text(opt.title).tag(opt.rawValue) }
                            }
                            .tint(.tgTextSecondaryDark)
                        }
                        .padding(.horizontal, 18).padding(.vertical, 10)
                    }
                    .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .padding(.horizontal, 16)

                    // Card 4: Облачный бэкап (Zero-Knowledge)
                    VStack(spacing: 0) {
                        Button {
                            Task {
                                if let json = try? JSONEncoder().encode(mesh.rooms) {
                                    await auth.uploadEncryptedBackup(plainData: json)
                                }
                            }
                        } label: {
                            HStack(spacing: 14) {
                                TgSettingsIcon(systemName: "icloud.and.arrow.up.fill", color: .tgOnline)
                                Text("Сохранить бэкап в облако").font(.system(size: 16)).foregroundColor(.white)
                                Spacer()
                            }
                            .padding(.horizontal, 18).padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)

                        Divider().background(Color.tgDividerDark).padding(.leading, 60)

                        Button {
                            Task {
                                if let data = await auth.restoreEncryptedBackup(),
                                   let restored = try? JSONDecoder().decode([ChatRoom].self, from: data) {
                                    await MainActor.run { mesh.rooms = restored }
                                }
                            }
                        } label: {
                            HStack(spacing: 14) {
                                TgSettingsIcon(systemName: "icloud.and.arrow.down.fill", color: .cyan)
                                Text("Восстановить из бэкапа").font(.system(size: 16)).foregroundColor(.white)
                                Spacer()
                            }
                            .padding(.horizontal, 18).padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)
                    }
                    .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .padding(.horizontal, 16)

                    // Card 5: Выход
                    if auth.isAuthenticated {
                        Button {
                            mesh.onlineRelay.disconnect()
                            auth.logout()
                        } label: {
                            HStack(spacing: 14) {
                                TgSettingsIcon(systemName: "rectangle.portrait.and.arrow.right", color: .tgDestructive)
                                Text("Выйти из аккаунта")
                                    .font(.system(size: 16))
                                    .foregroundColor(.tgDestructive)
                                Spacer()
                            }
                            .padding(.horizontal, 18).padding(.vertical, 12)
                            .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 32)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditProfile) {
            EditProfileSheet()
        }
    }
}

// MARK: - Edit Profile Sheet (VPS Synced)

struct EditProfileSheet: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var auth: AuthManager
    @Environment(\.dismiss) var dismiss
    @State private var nameInput = ""
    @State private var usernameInput = ""
    @State private var bioInput = ""
    @State private var selectedAvatar: PhotosPickerItem?
    @State private var isSaving = false
    @State private var errorMsg: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Spacer()
                        PhotosPicker(selection: $selectedAvatar, matching: .images) {
                            VStack(spacing: 8) {
                                if let data = mesh.myAvatarPhotoData, let img = UIImage(data: data) {
                                    Image(uiImage: img).resizable().scaledToFill().frame(width: 84, height: 84).clipShape(Circle())
                                } else {
                                    TgMonogramAvatar(name: nameInput.isEmpty ? mesh.myName : nameInput, size: 84)
                                }
                                Text("Выбрать фото").font(.subheadline).foregroundColor(.tgAccentLight)
                            }
                        }
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }

                Section("Данные профиля") {
                    TextField("Имя", text: $nameInput)
                    HStack {
                        Text("@").foregroundColor(.tgTextSecondaryDark)
                        TextField("username", text: $usernameInput)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                    TextField("О себе", text: $bioInput)
                }
                .listRowBackground(Color.tgSurface1Dark)

                if let err = errorMsg {
                    Section { Text(err).foregroundColor(.tgDestructive).font(.footnote) }
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.tgCanvasDark)
            .navigationTitle("Изменить профиль")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "..." : "Готово") {
                        isSaving = true
                        errorMsg = nil
                        Task {
                            let ok = await auth.updateProfile(username: usernameInput, displayName: nameInput, bio: bioInput)
                            await MainActor.run {
                                isSaving = false
                                if ok {
                                    mesh.myName = auth.displayName
                                    mesh.myUsername = auth.username
                                    mesh.myBio = auth.bio
                                    mesh.onlineRelay.connect(username: auth.username)
                                    dismiss()
                                } else {
                                    errorMsg = auth.errorMessage ?? "Ошибка сохранения"
                                }
                            }
                        }
                    }
                    .disabled(isSaving)
                }
            }
            .onAppear {
                nameInput = mesh.myName
                usernameInput = mesh.myUsername
                bioInput = mesh.myBio
            }
            .onChange(of: selectedAvatar) { newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self) {
                        await MainActor.run { mesh.myAvatarPhotoData = data }
                    }
                }
            }
        }
    }
}

// MARK: - 5. Auth Screen (Clean Telegram Email Onboarding)

struct AuthView: View {
    @EnvironmentObject var auth: AuthManager
    @EnvironmentObject var mesh: MeshManager
    @State private var isRegisterMode = true
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var username = ""
    @State private var displayName = ""

    var body: some View {
        ZStack {
            Color.tgCanvasDark.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    Spacer().frame(height: 28)

                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: [.tgAccentLight, .tgAccent], startPoint: .top, endPoint: .bottom))
                            .frame(width: 72, height: 72)
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 32))
                            .foregroundColor(.white)
                            .offset(x: -2, y: 1)
                    }

                    Text(isRegisterMode ? "Регистрация в Pulse" : "Вход в Pulse")
                        .font(.title2.bold())
                        .foregroundColor(.white)

                    Picker("", selection: $isRegisterMode) {
                        Text("Регистрация").tag(true)
                        Text("Вход").tag(false)
                    }
                    .pickerStyle(.segmented)

                    VStack(spacing: 12) {
                        TextField("Email", text: $email)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(14)
                            .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundColor(.white)

                        SecureField("Пароль (мин. 6 символов)", text: $password)
                            .padding(14)
                            .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundColor(.white)

                        if isRegisterMode {
                            HStack(spacing: 10) {
                                TextField("Код (6 цифр)", text: $code)
                                    .keyboardType(.numberPad)
                                    .padding(14)
                                    .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .foregroundColor(.white)

                                Button {
                                    Task { await auth.sendVerificationCode(email: email) }
                                } label: {
                                    Text(auth.codeSent ? "Повтор" : "Код")
                                        .font(.subheadline.bold())
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 16).padding(.vertical, 14)
                                        .background(Color.tgAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                .disabled(auth.isLoading || email.isEmpty)
                            }

                            TextField("@username", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(14)
                                .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .foregroundColor(.white)

                            TextField("Имя", text: $displayName)
                                .padding(14)
                                .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .foregroundColor(.white)
                        }
                    }

                    if let err = auth.errorMessage {
                        Text(err).font(.footnote).foregroundColor(.tgDestructive).multilineTextAlignment(.center)
                    }

                    Button {
                        Task {
                            let ok: Bool
                            if isRegisterMode {
                                ok = await auth.register(
                                    email: email,
                                    password: password,
                                    code: code,
                                    username: username,
                                    displayName: displayName.isEmpty ? username : displayName,
                                    publicKeyBase64: CryptoHelper.shared.myPublicKeyBase64
                                )
                            } else {
                                ok = await auth.login(email: email, password: password)
                            }
                            if ok {
                                await MainActor.run {
                                    mesh.myUsername = auth.username
                                    mesh.myName = auth.displayName
                                    mesh.myBio = auth.bio
                                    mesh.onlineRelay.connect(username: auth.username)
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if auth.isLoading { ProgressView().tint(.white) }
                            else { Text(isRegisterMode ? "Создать аккаунт" : "Войти").font(.headline).foregroundColor(.white) }
                            Spacer()
                        }
                        .padding(.vertical, 15)
                        .background(Color.tgAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .disabled(auth.isLoading)
                }
                .padding(.horizontal, 24)
            }
        }
    }
}
