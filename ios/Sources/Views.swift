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
    @State private var selectedTab: AppTab = .chats

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                // iOS 26+: Native Liquid Glass TabView
                TabView(selection: $selectedTab) {
                    NavigationStack { ChatsView() }
                        .tabItem { Label(AppTab.chats.title, image: AppTab.chats.assetIcon) }
                        .tag(AppTab.chats)

                    NavigationStack { SettingsView() }
                        .tabItem { Label(AppTab.settings.title, image: AppTab.settings.assetIcon) }
                        .tag(AppTab.settings)
                }
                .tint(.tgAccent)
            } else {
                // iOS < 26: Floating Frosted Matte Capsule Bar (matches Figma mockup)
                ZStack(alignment: .bottom) {
                    Group {
                        switch selectedTab {
                        case .chats: NavigationStack { ChatsView() }
                        case .settings: NavigationStack { SettingsView() }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    HStack(spacing: 0) {
                        ForEach(AppTab.allCases, id: \.self) { tab in
                            Button {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                    selectedTab = tab
                                }
                            } label: {
                                VStack(spacing: 3) {
                                    Image(tab.assetIcon)
                                        .renderingMode(.template)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 22, height: 22)
                                    Text(tab.title).font(.tgTabLabel)
                                }
                                .frame(maxWidth: .infinity)
                                .foregroundColor(selectedTab == tab ? .tgAccent : .tgTextSecondaryDark)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(height: 60)
                    .padding(.horizontal, 16)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.tgGlassStroke, lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.12), radius: 14, y: 4)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)
                }
            }
        }
        .onAppear {
            if !mesh.myUsername.isEmpty {
                mesh.onlineRelay.connect(username: mesh.myUsername)
            }
        }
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
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(color)
                .frame(width: 34, height: 34)
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
        }
    }
}

// MARK: - 1. Telegram iOS 26 Chats Screen (Edge-to-Edge OLED Black)

struct ChatsView: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var auth: AuthManager
    @State private var searchText = ""
    @State private var activeChatRoom: ChatRoom?
    @State private var selectedProfile: RemoteUserProfile?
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
                        mesh.onlineRelay.searchResults = []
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
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.tgSurface1Dark.opacity(0.6))

                        if mesh.onlineRelay.searchResults.isEmpty {
                            Text("Никого не найдено")
                                .font(.subheadline)
                                .foregroundColor(.tgTextSecondaryDark)
                                .padding(.vertical, 24)
                        } else {
                            ForEach(mesh.onlineRelay.searchResults) { user in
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
            mesh.onlineRelay.searchUsers(query: query)
        }
        .sheet(item: $selectedProfile) { user in
            TelegramProfileView(
                name: user.display_name,
                username: user.username,
                bio: user.bio,
                isVerified: user.verified || user.username.lowercased() == "pulse_creator",
                onMessage: {
                    let room = mesh.openOnlineChat(username: user.username)
                    selectedProfile = nil
                    searchText = ""
                    mesh.onlineRelay.searchResults = []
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
    @EnvironmentObject var mesh: MeshManager
    let room: ChatRoom

    private var lastMsg: ChatMessage? {
        (mesh.messagesByChat[room.id] ?? []).last
    }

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
                    if let last = lastMsg {
                        Text(last.timestamp, style: .time)
                            .font(.tgTimestampList)
                            .foregroundColor(.tgTextSecondaryDark)
                    }
                }

                HStack(alignment: .center) {
                    Text(lastMsg?.text ?? "Нет сообщений")
                        .font(.tgChatPreview)
                        .foregroundColor(.tgTextSecondaryDark)
                        .lineLimit(2)
                    Spacer()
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
    @State private var selectedTTL: TTLOption = .off
    @State private var showProfile = false
    @State private var peerProfile: RemoteUserProfile?
    @State private var showChatSearch = false
    @State private var chatSearchQuery = ""
    @State private var isVoiceLocked = false
    @State private var voiceDragOffset: CGSize = .zero
    @State private var pulseWave = false
    @State private var voicePressStart: Date?
    @State private var showVoiceHint = false

    private var peerUsername: String {
        room.title.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
    }

    private var currentMessages: [ChatMessage] {
        let all = mesh.messagesByChat[room.id] ?? []
        let q = chatSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if showChatSearch && !q.isEmpty {
            return all.filter { $0.text.localizedCaseInsensitiveContains(q) }
        }
        return all
    }

    var body: some View {
        ZStack {
            // Pure OLED Black Chat Canvas (matches photo_7)
            Color.tgCanvasDark.ignoresSafeArea()

            VStack(spacing: 0) {
                // Floating Telegram iOS 26 Liquid Glass Header (Back pill | Title+Status pill | Avatar circle)
                HStack(spacing: 10) {
                    Button {
                        if !mesh.voiceAndNotify.isRecording { dismiss() }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.tgTextPrimaryDark)
                            .opacity(mesh.voiceAndNotify.isRecording ? 0.35 : 1.0)
                            .tgGlassCircle(size: 40)
                    }
                    .disabled(mesh.voiceAndNotify.isRecording)

                    Spacer()

                    Button { showProfile = true } label: {
                        VStack(spacing: 1) {
                            Text(peerProfile?.display_name ?? room.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(peerProfile?.statusText ?? "был(а) недавно")
                                .font(.system(size: 12))
                                .foregroundColor((peerProfile?.isOnlineNow == true) ? .tgAccentLight : .tgTextSecondaryDark)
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

                if showChatSearch {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundColor(.tgTextSecondaryDark)
                        TextField("Искать в чате", text: $chatSearchQuery)
                            .foregroundColor(.white)
                            .autocorrectionDisabled()
                        Button {
                            chatSearchQuery = ""
                            showChatSearch = false
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.tgTextSecondaryDark)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .tgGlassPill()
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                }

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
                                    TgBubbleRow(msg: msg)
                                        .id(msg.id)
                                        .transition(.asymmetric(
                                            insertion: .scale(scale: 0.88, anchor: msg.isFromMe ? .bottomTrailing : .bottomLeading).combined(with: .opacity),
                                            removal: .opacity
                                        ))
                                }
                            }
                            .animation(.spring(response: 0.30, dampingFraction: 0.78), value: currentMessages.count)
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

                // Floating Telegram iOS 26 Compose Bar + Hold/Lock/Swipe-to-Cancel Voice Recording
                ZStack(alignment: .bottomTrailing) {
                    // Tooltip on quick tap: "Удерживайте, чтобы записать голосовое"
                    if showVoiceHint && !mesh.voiceAndNotify.isRecording {
                        Text("Удерживайте, чтобы записать голосовое")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.tgTextPrimaryDark)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.tgGlassFill, in: Capsule())
                            .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                            .offset(x: -10, y: -56)
                            .transition(.scale(scale: 0.85, anchor: .bottomTrailing).combined(with: .opacity))
                    }

                    // Floating Lock Pill above Mic (slide UP to lock; when locked stays visible with ⌄ so pulling DOWN unlocks)
                    if mesh.voiceAndNotify.isRecording {
                        VStack(spacing: 6) {
                            Image(systemName: (isVoiceLocked || voiceDragOffset.height < -45) ? "lock.fill" : "lock.open.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor((isVoiceLocked || voiceDragOffset.height < -45) ? .tgAccentLight : .tgTextPrimaryDark)
                            Image(systemName: isVoiceLocked ? "chevron.down" : "chevron.up")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(isVoiceLocked ? .tgAccentLight : .tgTextSecondaryDark)
                        }
                        .frame(width: 40, height: 68)
                        .background(Color.tgGlassFill, in: Capsule())
                        .offset(x: -10, y: -64 + (isVoiceLocked ? max(0, min(32, voiceDragOffset.height * 0.45)) : max(-24, min(0, voiceDragOffset.height * 0.35))))
                        .gesture(
                            DragGesture(minimumDistance: 10)
                                .onChanged { val in
                                    if isVoiceLocked && val.translation.height > 0 {
                                        voiceDragOffset = val.translation
                                    }
                                }
                                .onEnded { val in
                                    if isVoiceLocked && val.translation.height > 32 {
                                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                            isVoiceLocked = false
                                            voiceDragOffset = .zero
                                        }
                                    } else {
                                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                            voiceDragOffset = .zero
                                        }
                                    }
                                }
                        )
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }

                    HStack(alignment: .bottom, spacing: 8) {
                        if mesh.voiceAndNotify.isRecording && isVoiceLocked {
                            // Locked mode: Cancel button on left
                            Button {
                                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    isVoiceLocked = false
                                    voiceDragOffset = .zero
                                    pulseWave = false
                                }
                                mesh.voiceAndNotify.cancelRecording()
                            } label: {
                                Image(systemName: "trash.fill")
                                    .font(.system(size: 17))
                                    .foregroundColor(.tgDestructive)
                                    .tgGlassCircle(size: 40)
                            }
                            .transition(.scale.combined(with: .opacity))
                        } else if !mesh.voiceAndNotify.isRecording {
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
                                    if let item = newItem, let data = try? await item.loadTransferable(type: Data.self) {
                                        await MainActor.run { mesh.sendPhoto(data, in: room.id, ttl: selectedTTL) }
                                    }
                                }
                            }
                            .transition(.scale.combined(with: .opacity))
                        }

                        if mesh.voiceAndNotify.isRecording {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(Color.tgDestructive)
                                    .frame(width: 9, height: 9)
                                    .scaleEffect(pulseWave ? 1.35 : 0.85)
                                    .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: pulseWave)

                                Text(String(format: "%d:%02d", mesh.voiceAndNotify.recordingSeconds / 60, mesh.voiceAndNotify.recordingSeconds % 60))
                                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                    .foregroundColor(.white)

                                Spacer()

                                if isVoiceLocked {
                                    HStack(spacing: 4) {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 11, weight: .semibold))
                                        Text("Вниз — разфиксировать")
                                            .font(.system(size: 12, weight: .medium))
                                    }
                                    .foregroundColor(.tgTextSecondaryDark)
                                } else {
                                    HStack(spacing: 4) {
                                        Image(systemName: "chevron.left")
                                            .font(.system(size: 11, weight: .semibold))
                                        Text("Влево — отмена")
                                            .font(.system(size: 13))
                                    }
                                    .foregroundColor(.tgTextSecondaryDark)
                                    .offset(x: min(0, voiceDragOffset.width * 0.45))
                                    .opacity(Double(max(0.15, 1.0 + voiceDragOffset.width / 110.0)))
                                }
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .background(Color.tgGlassFill, in: Capsule())
                            .gesture(
                                DragGesture(minimumDistance: 15).onEnded { val in
                                    if isVoiceLocked && val.translation.height > 32 {
                                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                            isVoiceLocked = false
                                        }
                                    }
                                }
                            )
                            .transition(.move(edge: .trailing).combined(with: .opacity))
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

                        if !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button {
                                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
                                    mesh.sendText(inputText, in: room.id, ttl: selectedTTL)
                                    inputText = ""
                                }
                            } label: {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 40, height: 40)
                                    .background(Color.tgAccent, in: Circle())
                            }
                            .transition(.scale.combined(with: .opacity))
                        } else if mesh.voiceAndNotify.isRecording && isVoiceLocked {
                            // Locked mode: Blue Send button on right
                            Button {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                mesh.voiceAndNotify.stopRecording { data in
                                    mesh.sendVoice(data, in: room.id, ttl: selectedTTL)
                                }
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    isVoiceLocked = false
                                    voiceDragOffset = .zero
                                    pulseWave = false
                                }
                            } label: {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 40, height: 40)
                                    .background(Color.tgAccent, in: Circle())
                            }
                            .transition(.scale.combined(with: .opacity))
                        } else {
                            // Hold-to-record Mic with Slide-Up-to-Lock & Slide-Left-to-Cancel
                            ZStack {
                                if mesh.voiceAndNotify.isRecording {
                                    Circle()
                                        .fill(Color.tgAccent.opacity(0.28))
                                        .frame(width: 72, height: 72)
                                        .scaleEffect(pulseWave ? 1.18 : 0.92)
                                        .animation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true), value: pulseWave)
                                }
                                Image("TgMic")
                                    .renderingMode(.template)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 22, height: 22)
                                    .foregroundColor(.white)
                                    .frame(width: mesh.voiceAndNotify.isRecording ? 52 : 40, height: mesh.voiceAndNotify.isRecording ? 52 : 40)
                                    .background(mesh.voiceAndNotify.isRecording ? Color.tgAccent : Color.tgGlassFill, in: Circle())
                                    .overlay(Circle().stroke(Color.tgGlassStroke, lineWidth: 0.6))
                            }
                            .frame(width: 40, height: 40)
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { val in
                                        if !mesh.voiceAndNotify.isRecording {
                                            voicePressStart = Date()
                                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                            mesh.voiceAndNotify.startRecording()
                                            withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                                                pulseWave = true
                                            }
                                        }
                                        if !isVoiceLocked {
                                            voiceDragOffset = val.translation
                                            if val.translation.height < -65 {
                                                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                                                withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
                                                    isVoiceLocked = true
                                                    voiceDragOffset = .zero
                                                }
                                            } else if val.translation.width < -95 {
                                                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                                    voiceDragOffset = .zero
                                                    pulseWave = false
                                                }
                                                mesh.voiceAndNotify.cancelRecording()
                                            }
                                        }
                                    }
                                    .onEnded { _ in
                                        if mesh.voiceAndNotify.isRecording && !isVoiceLocked {
                                            let held = Date().timeIntervalSince(voicePressStart ?? Date())
                                            if held < 0.28 {
                                                // Quick tap -> cancel & show hint tooltip with haptic
                                                mesh.voiceAndNotify.cancelRecording()
                                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                                    voiceDragOffset = .zero
                                                    pulseWave = false
                                                    showVoiceHint = true
                                                }
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                                                    withAnimation(.easeOut(duration: 0.2)) { showVoiceHint = false }
                                                }
                                            } else {
                                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                                mesh.voiceAndNotify.stopRecording { data in
                                                    mesh.sendVoice(data, in: room.id, ttl: selectedTTL)
                                                }
                                                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                                    voiceDragOffset = .zero
                                                    pulseWave = false
                                                }
                                            }
                                        }
                                    }
                            )
                        }
                    }
                    .animation(.spring(response: 0.26, dampingFraction: 0.82), value: mesh.voiceAndNotify.isRecording)
                    .animation(.spring(response: 0.26, dampingFraction: 0.82), value: isVoiceLocked)
                    .animation(.spring(response: 0.22, dampingFraction: 0.82), value: inputText.isEmpty)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            mesh.onlineRelay.fetchUserProfile(username: peerUsername) { prof in
                self.peerProfile = prof
            }
        }
        .sheet(isPresented: $showProfile) {
            TelegramProfileView(
                name: peerProfile?.display_name ?? room.title,
                username: peerUsername,
                bio: peerProfile?.bio ?? "",
                isVerified: peerProfile?.verified == true || peerUsername == "pulse_creator",
                onMessage: { showProfile = false },
                onSearch: {
                    showProfile = false
                    showChatSearch = true
                },
                onClearHistory: {
                    mesh.messagesByChat[room.id] = []
                    showProfile = false
                }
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
                    let isPlaying = mesh.voiceAndNotify.playingMessageId == msg.id
                    Button { mesh.voiceAndNotify.playAudio(audio, messageId: msg.id) } label: {
                        HStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(msg.isFromMe ? Color.white : Color.tgAccent)
                                    .frame(width: 38, height: 38)
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(msg.isFromMe ? .tgAccent : .white)
                                    .offset(x: isPlaying ? 0 : 1.5)
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                // Telegram-style 26-bar voice waveform spectrogram
                                HStack(alignment: .center, spacing: 2.5) {
                                    ForEach(0..<26, id: \.self) { i in
                                        let raw: Int = (abs(msg.id.hashValue) &+ (i &* 37) &+ (audio.count % 19)) % 18
                                        let h: CGFloat = CGFloat(6 + abs(raw))
                                        Capsule()
                                            .fill(msg.isFromMe ? Color.white.opacity(isPlaying ? 0.95 : 0.65) : Color.tgAccent.opacity(isPlaying ? 0.95 : 0.55))
                                            .frame(width: 2.5, height: h)
                                    }
                                }
                                .frame(height: 24)
                                HStack(spacing: 6) {
                                    Text(String(format: "0:%02d", max(1, audio.count / 2200)))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(msg.isFromMe ? .white.opacity(0.75) : .tgTextSecondaryDark)
                                    Spacer()
                                    Text(msg.timestamp, style: .time)
                                        .font(.tgTimestampBubble)
                                        .foregroundColor(msg.isFromMe ? .white.opacity(0.68) : .tgTextSecondaryDark)
                                    if msg.isFromMe {
                                        Text(msg.status == .delivered ? "✓✓" : "✓")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(.white.opacity(0.9))
                                    }
                                }
                            }
                            .frame(width: 156)
                        }
                    }
                    .buttonStyle(.plain)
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

struct FlowLayoutChips: View {
    let items: [String]
    var onTap: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items, id: \.self) { item in
                    Button { onTap(item) } label: {
                        Text(item)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.tgAccentLight)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.tgAccent.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct TelegramProfileView: View {
    @EnvironmentObject var mesh: MeshManager
    @Environment(\.dismiss) var dismiss
    let name: String
    let username: String
    let bio: String
    let isVerified: Bool
    var onMessage: () -> Void
    var onSearch: (() -> Void)? = nil
    var onClearHistory: (() -> Void)? = nil

    @State private var copied = false
    @State private var liveProfile: RemoteUserProfile?
    @State private var isMuted = false
    @State private var isBlocked = false
    @State private var alertMessage: String?

    private var muteKey: String { "pulse_mute_\(username.lowercased())" }
    private var blockKey: String { "pulse_block_\(username.lowercased())" }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.tgCanvasDark.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    // Centered 104pt Avatar (real VPS photo if set, else monogram) + Name + Real Online / Last Seen Status
                    VStack(spacing: 8) {
                        if let imgData = liveProfile?.avatarImageData, let uiImg = UIImage(data: imgData) {
                            Image(uiImage: uiImg)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 104, height: 104)
                                .clipShape(Circle())
                        } else {
                            TgMonogramAvatar(name: liveProfile?.display_name ?? name, size: 104)
                        }
                        HStack(spacing: 5) {
                            Text(liveProfile?.display_name ?? name)
                                .font(.system(size: 26, weight: .bold))
                                .foregroundColor(.white)
                            if isVerified || liveProfile?.verified == true {
                                Image(systemName: "checkmark.seal.fill")
                                    .foregroundColor(.tgAccent)
                            }
                        }
                        Text(liveProfile?.statusText ?? "был(а) недавно")
                            .font(.system(size: 14))
                            .foregroundColor((liveProfile?.isOnlineNow == true) ? .tgAccentLight : .tgTextSecondaryDark)
                    }
                    .padding(.top, 52)

                    // 5 Working Telegram iOS 26 Action Buttons (звонок, видео, звук, поиск, ещё)
                    HStack(spacing: 8) {
                        tgProfileBtn(asset: "TgProfileCall", title: "звонок") {
                            alertMessage = "Аудиозвонки (WebRTC) появятся в следующем обновлении Pulse."
                        }
                        tgProfileBtn(system: "video.fill", title: "видео") {
                            alertMessage = "Видеозвонки (WebRTC) появятся в следующем обновлении Pulse."
                        }
                        tgProfileBtn(
                            asset: isMuted ? nil : "TgProfileMute",
                            system: isMuted ? "bell.slash.fill" : nil,
                            title: isMuted ? "выкл." : "звук"
                        ) {
                            isMuted.toggle()
                            UserDefaults.standard.set(isMuted, forKey: muteKey)
                        }
                        tgProfileBtn(asset: "TgProfileSearch", title: "поиск") {
                            if let onSearch = onSearch {
                                onSearch()
                            } else {
                                onMessage()
                            }
                        }
                        Menu {
                            Button {
                                UIPasteboard.general.string = "@\(username)"
                                copied = true
                            } label: {
                                Label("Скопировать @\(username)", systemImage: "doc.on.doc")
                            }
                            if let onClearHistory = onClearHistory {
                                Button(role: .destructive) {
                                    onClearHistory()
                                } label: {
                                    Label("Удалить переписку", systemImage: "trash")
                                }
                            }
                            Button(role: isBlocked ? nil : .destructive) {
                                isBlocked.toggle()
                                UserDefaults.standard.set(isBlocked, forKey: blockKey)
                            } label: {
                                Label(isBlocked ? "Разблокировать" : "Заблокировать", systemImage: isBlocked ? "hand.raised.slash" : "hand.raised")
                            }
                        } label: {
                            VStack(spacing: 5) {
                                Image("TgProfileMore")
                                    .renderingMode(.template)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 22, height: 22)
                                Text("ещё").font(.system(size: 11))
                            }
                            .foregroundColor(.tgAccentLight)
                            .frame(maxWidth: .infinity)
                            .frame(height: 60)
                            .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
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
                            .buttonStyle(.plain)
                            Divider().background(Color.tgDividerDark).padding(.leading, 18)
                        }

                        if let extras = liveProfile?.extra_usernames, !extras.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("дополнительные имена (\(extras.count))")
                                    .font(.system(size: 13))
                                    .foregroundColor(.tgTextSecondaryDark)
                                FlowLayoutChips(items: extras.map { "@\($0)" }) { tapped in
                                    UIPasteboard.general.string = tapped
                                    copied = true
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            Divider().background(Color.tgDividerDark).padding(.leading, 18)
                        }

                        let shownBio = (liveProfile?.bio.isEmpty == false) ? (liveProfile?.bio ?? bio) : bio
                        if !shownBio.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("о себе")
                                    .font(.system(size: 13))
                                    .foregroundColor(.tgTextSecondaryDark)
                                Text(shownBio)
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
                        .buttonStyle(.plain)

                        Divider().background(Color.tgDividerDark).padding(.leading, 18)

                        Button {
                            isBlocked.toggle()
                            UserDefaults.standard.set(isBlocked, forKey: blockKey)
                        } label: {
                            Text(isBlocked ? "Разблокировать" : "Заблокировать")
                                .font(.system(size: 16))
                                .foregroundColor(isBlocked ? .tgAccentLight : .tgDestructive)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 14)
                        }
                        .buttonStyle(.plain)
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
        .onAppear {
            isMuted = UserDefaults.standard.bool(forKey: muteKey)
            isBlocked = UserDefaults.standard.bool(forKey: blockKey)
            mesh.onlineRelay.fetchUserProfile(username: username) { prof in
                self.liveProfile = prof
            }
        }
        .alert("Pulse", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("ОК", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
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

                    // Card 3: Облачный бэкап (Zero-Knowledge)
                    VStack(spacing: 0) {
                        Button {
                            if let data = mesh.exportHistoryData() {
                                auth.uploadEncryptedBackup(historyData: data)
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
                            auth.restoreEncryptedBackup { data in
                                mesh.importHistoryData(data)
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
                    Button("Готово") {
                        let clean = usernameInput.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
                        mesh.myName = nameInput
                        mesh.myUsername = clean
                        mesh.myBio = bioInput
                        var b64Photo: String? = nil
                        if let raw = mesh.myAvatarPhotoData, let img = UIImage(data: raw) {
                            let target = CGSize(width: 256, height: 256)
                            let renderer = UIGraphicsImageRenderer(size: target)
                            let resized = renderer.image { _ in img.draw(in: CGRect(origin: .zero, size: target)) }
                            b64Photo = resized.jpegData(compressionQuality: 0.72)?.base64EncodedString()
                        }
                        auth.syncProfile(username: clean, displayName: nameInput, bio: bioInput, avatar: mesh.myAvatar, avatarPhotoBase64: b64Photo) { newTok in
                            mesh.onlineRelay.connect(username: clean, explicitToken: newTok)
                        }
                        dismiss()
                    }
                }
            }
            .onAppear {
                nameInput = mesh.myName
                usernameInput = mesh.myUsername
                bioInput = mesh.myBio
            }
            .onChange(of: selectedAvatar) { newItem in
                Task {
                    if let item = newItem, let data = try? await item.loadTransferable(type: Data.self) {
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
    @State private var showCodeStep = false
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var username = ""
    @State private var displayName = ""

    var body: some View {
        ZStack {
            Color.tgCanvasDark.ignoresSafeArea()
            if showCodeStep && isRegisterMode {
                // Separate Screen 8: 6-Digit Email Code Verification
                VStack(spacing: 0) {
                    HStack {
                        Button {
                            withAnimation(.snappy) { showCodeStep = false }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.tgTextPrimaryDark)
                                .tgGlassCircle(size: 40)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)

                    ScrollView {
                        VStack(spacing: 16) {
                            Spacer().frame(height: 24)

                            ZStack {
                                Circle().fill(Color.tgAccent).frame(width: 76, height: 76)
                                Image(systemName: "envelope.fill")
                                    .font(.system(size: 32))
                                    .foregroundColor(.white)
                            }

                            Text("Введите код")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.tgTextPrimaryDark)

                            Text("Мы отправили 6-значный код\nна вашу почту \(email)")
                                .font(.system(size: 15))
                                .foregroundColor(.tgTextSecondaryDark)
                                .multilineTextAlignment(.center)

                            // 6 Digit Boxes synced to hidden TextField
                            ZStack {
                                HStack(spacing: 8) {
                                    ForEach(0..<6, id: \.self) { idx in
                                        let ch = idx < code.count ? String(code[code.index(code.startIndex, offsetBy: idx)]) : ""
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .fill(Color.tgSurface1Dark)
                                            Text(ch)
                                                .font(.system(size: 22, weight: .bold))
                                                .foregroundColor(.tgTextPrimaryDark)
                                        }
                                        .frame(width: 48, height: 56)
                                    }
                                }

                                TextField("", text: Binding(
                                    get: { code },
                                    set: { code = String($0.filter { $0.isNumber }.prefix(6)) }
                                ))
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .foregroundColor(.clear)
                                .accentColor(.clear)
                                .frame(height: 56)
                            }
                            .padding(.vertical, 8)

                            Button {
                                auth.sendVerificationCode(email: email)
                            } label: {
                                Text("Отправить код повторно")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.tgAccent)
                            }
                            .disabled(auth.isLoading)

                            if !auth.statusMessage.isEmpty {
                                Text(auth.statusMessage)
                                    .font(.footnote)
                                    .foregroundColor(.tgDestructive)
                                    .multilineTextAlignment(.center)
                            }

                            Button {
                                auth.register(
                                    email: email,
                                    password: password,
                                    code: code,
                                    username: username,
                                    displayName: displayName.isEmpty ? username : displayName,
                                    publicKey: mesh.crypto.publicKeyBase64
                                ) { u, name, bio, av in
                                    mesh.myUsername = u
                                    mesh.myName = name
                                    mesh.myBio = bio
                                    mesh.myAvatar = av
                                    mesh.onlineRelay.connect(username: u)
                                }
                            } label: {
                                HStack {
                                    Spacer()
                                    if auth.isLoading { ProgressView().tint(.white) }
                                    else { Text("Подтвердить").font(.headline).foregroundColor(.white) }
                                    Spacer()
                                }
                                .padding(.vertical, 15)
                                .background(Color.tgAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .disabled(auth.isLoading || code.count < 6)
                            .padding(.top, 8)
                        }
                        .padding(.horizontal, 24)
                    }
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                // Screen 7: Registration / Login (NO email code field here!)
                ScrollView {
                    VStack(spacing: 18) {
                        Spacer().frame(height: 28)

                        ZStack {
                            Circle()
                                .fill(LinearGradient(colors: [.tgAccentLight, .tgAccent], startPoint: .top, endPoint: .bottom))
                                .frame(width: 72, height: 72)
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 32, weight: .semibold))
                                .foregroundColor(.white)
                        }

                        Text(isRegisterMode ? "Регистрация в Pulse" : "Вход в Pulse")
                            .font(.title2.bold())
                            .foregroundColor(.tgTextPrimaryDark)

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
                                .foregroundColor(.tgTextPrimaryDark)

                            SecureField("Пароль (мин. 6 символов)", text: $password)
                                .padding(14)
                                .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .foregroundColor(.tgTextPrimaryDark)

                            if isRegisterMode {
                                TextField("@username", text: $username)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .padding(14)
                                    .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .foregroundColor(.tgTextPrimaryDark)

                                TextField("Имя", text: $displayName)
                                    .padding(14)
                                    .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .foregroundColor(.tgTextPrimaryDark)
                            }
                        }

                        if !auth.statusMessage.isEmpty {
                            Text(auth.statusMessage).font(.footnote).foregroundColor(.tgDestructive).multilineTextAlignment(.center)
                        }

                        Button {
                            if isRegisterMode {
                                auth.sendVerificationCode(email: email) {
                                    withAnimation(.snappy) { showCodeStep = true }
                                }
                            } else {
                                auth.login(email: email, password: password, publicKey: mesh.crypto.publicKeyBase64) { u, name, bio, av in
                                    mesh.myUsername = u
                                    mesh.myName = name
                                    mesh.myBio = bio
                                    mesh.myAvatar = av
                                    mesh.onlineRelay.connect(username: u)
                                }
                            }
                        } label: {
                            HStack {
                                Spacer()
                                if auth.isLoading { ProgressView().tint(.white) }
                                else { Text(isRegisterMode ? "Продолжить" : "Войти").font(.headline).foregroundColor(.white) }
                                Spacer()
                            }
                            .padding(.vertical, 15)
                            .background(Color.tgAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .disabled(auth.isLoading || !email.contains("@") || password.count < 6)
                    }
                    .padding(.horizontal, 24)
                }
            }
        }
        .animation(.snappy, value: showCodeStep)
    }
}
