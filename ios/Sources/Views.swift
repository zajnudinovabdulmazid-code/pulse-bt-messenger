import SwiftUI
import PhotosUI

enum AppTab: Int, CaseIterable {
    case chats, settings

    var title: String {
        switch self {
        case .chats: return "Р§Р°С‚С‹"
        case .settings: return "РќР°СЃС‚СЂРѕР№РєРё"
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
                .foregroundColor(.tgTextPrimaryDark)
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
                    Text("РР·Рј.")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.tgTextPrimaryDark)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .tgGlassPill()
                }

                Spacer()

                Text("Р§Р°С‚С‹")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.tgTextPrimaryDark)

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        withAnimation(.snappy) { showSearchField = true }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.tgTextPrimaryDark)
                            .tgGlassCircle(size: 36)
                    }

                    Button {
                        withAnimation(.snappy) { showSearchField = true }
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.tgTextPrimaryDark)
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
                TextField("РџРѕРёСЃРє РїРѕ @username", text: $searchText)
                    .font(.system(size: 16))
                    .foregroundColor(.tgTextPrimaryDark)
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
                            Text("Р“Р›РћР‘РђР›Р¬РќР«Р™ РџРћРРЎРљ")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.tgTextSecondaryDark)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.tgSurface1Dark.opacity(0.6))

                        if mesh.onlineRelay.searchResults.isEmpty {
                            Text("РќРёРєРѕРіРѕ РЅРµ РЅР°Р№РґРµРЅРѕ")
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
                                                    .foregroundColor(.tgTextPrimaryDark)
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
                            Text("РќРµС‚ С‡Р°С‚РѕРІ")
                                .font(.title3.weight(.semibold))
                                .foregroundColor(.tgTextPrimaryDark)
                            Text("Р’РІРµРґРёС‚Рµ @username РІ РїРѕРёСЃРєРµ РІС‹С€Рµ,\nС‡С‚РѕР±С‹ РЅР°Р№С‚Рё СЃРѕР±РµСЃРµРґРЅРёРєР° Рё РЅР°С‡Р°С‚СЊ РїРµСЂРµРїРёСЃРєСѓ")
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
                                    Label("РЈРґР°Р»РёС‚СЊ С‡Р°С‚", systemImage: "trash")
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
                        .foregroundColor(.tgTextPrimaryDark)
                        .lineLimit(1)
                    Spacer()
                    if let last = lastMsg {
                        Text(last.timestamp, style: .time)
                            .font(.tgTimestampList)
                            .foregroundColor(.tgTextSecondaryDark)
                    }
                }

                HStack(alignment: .center) {
                    Text(lastMsg?.text ?? "РќРµС‚ СЃРѕРѕР±С‰РµРЅРёР№")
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
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.tgTextPrimaryDark)
                            .tgGlassCircle(size: 40)
                    }

                    Spacer()

                    Button { showProfile = true } label: {
                        VStack(spacing: 1) {
                            Text(peerProfile?.display_name ?? room.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.tgTextPrimaryDark)
                                .lineLimit(1)
                            Text(peerProfile?.statusText ?? "Р±С‹Р»(Р°) РЅРµРґР°РІРЅРѕ")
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
                        TextField("РСЃРєР°С‚СЊ РІ С‡Р°С‚Рµ", text: $chatSearchQuery)
                            .foregroundColor(.tgTextPrimaryDark)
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
                                    Text("РЎРѕРѕР±С‰РµРЅРёР№ РїРѕРєР° РЅРµС‚...")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(.tgTextPrimaryDark)
                                    Text("РћС‚РїСЂР°РІСЊС‚Рµ СЃРѕРѕР±С‰РµРЅРёРµ,\nС‡С‚РѕР±С‹ РЅР°С‡Р°С‚СЊ РїРµСЂРµРїРёСЃРєСѓ")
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
                    // Floating Lock Pill above Mic while holding (slide up to lock)
                    if mesh.voiceAndNotify.isRecording && !isVoiceLocked {
                        VStack(spacing: 6) {
                            Image(systemName: voiceDragOffset.height < -45 ? "lock.fill" : "lock.open.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(voiceDragOffset.height < -45 ? .tgAccentLight : .white)
                            Image(systemName: "chevron.up")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.tgTextSecondaryDark)
                        }
                        .frame(width: 40, height: 68)
                        .tgGlassPill()
                        .offset(x: -10, y: -64 + max(-24, min(0, voiceDragOffset.height * 0.35)))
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
                                    .foregroundColor(.tgTextPrimaryDark)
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
                                    .foregroundColor(.tgTextPrimaryDark)

                                Spacer()

                                if isVoiceLocked {
                                    Text("Р—Р°С„РёРєСЃРёСЂРѕРІР°РЅРѕ")
                                        .font(.caption.weight(.medium))
                                        .foregroundColor(.tgAccentLight)
                                } else {
                                    HStack(spacing: 4) {
                                        Image(systemName: "chevron.left")
                                            .font(.system(size: 11, weight: .semibold))
                                        Text("Р’Р»РµРІРѕ вЂ” РѕС‚РјРµРЅР°")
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
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                        } else {
                            TextField("РЎРѕРѕР±С‰РµРЅРёРµ", text: $inputText, axis: .vertical)
                                .font(.system(size: 16))
                                .foregroundColor(.tgTextPrimaryDark)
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
                                    .foregroundColor(.tgTextPrimaryDark)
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
                                    .foregroundColor(.tgTextPrimaryDark)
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
                                    .foregroundColor(.tgTextPrimaryDark)
                                    .frame(width: mesh.voiceAndNotify.isRecording ? 52 : 40, height: mesh.voiceAndNotify.isRecording ? 52 : 40)
                                    .background(mesh.voiceAndNotify.isRecording ? Color.tgAccent : Color.tgGlassFill, in: Circle())
                                    .overlay(Circle().stroke(Color.tgGlassStroke, lineWidth: 0.6))
                            }
                            .frame(width: 40, height: 40)
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { val in
                                        if !mesh.voiceAndNotify.isRecording {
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
                    Button { mesh.voiceAndNotify.playAudio(audio, messageId: msg.id) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: mesh.voiceAndNotify.playingMessageId == msg.id ? "stop.circle.fill" : "play.circle.fill").font(.system(size: 28)).foregroundColor(.tgTextPrimaryDark)
                            Text("Р“РѕР»РѕСЃРѕРІРѕРµ СЃРѕРѕР±С‰РµРЅРёРµ").font(.tgBubbleBody).foregroundColor(.tgTextPrimaryDark)
                        }
                    }
                } else {
                    HStack(alignment: .bottom, spacing: 6) {
                        Text(msg.text)
                            .font(.tgBubbleBody)
                            .foregroundColor(.tgTextPrimaryDark)
                        HStack(spacing: 2) {
                            Text(msg.timestamp, style: .time)
                                .font(.tgTimestampBubble)
                                .foregroundColor(.white.opacity(0.62))
                            if msg.isFromMe {
                                Text(msg.status == .delivered ? "вњ“вњ“" : "вњ“")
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
                    // Centered 104pt Avatar + Name + Real Online / Last Seen Status
                    VStack(spacing: 8) {
                        TgMonogramAvatar(name: liveProfile?.display_name ?? name, size: 104)
                        HStack(spacing: 5) {
                            Text(liveProfile?.display_name ?? name)
                                .font(.system(size: 26, weight: .bold))
                                .foregroundColor(.tgTextPrimaryDark)
                            if isVerified || liveProfile?.verified == true {
                                Image(systemName: "checkmark.seal.fill")
                                    .foregroundColor(.tgAccent)
                            }
                        }
                        Text(liveProfile?.statusText ?? "Р±С‹Р»(Р°) РЅРµРґР°РІРЅРѕ")
                            .font(.system(size: 14))
                            .foregroundColor((liveProfile?.isOnlineNow == true) ? .tgAccentLight : .tgTextSecondaryDark)
                    }
                    .padding(.top, 52)

                    // 5 Working Telegram iOS 26 Action Buttons (Р·РІРѕРЅРѕРє, РІРёРґРµРѕ, Р·РІСѓРє, РїРѕРёСЃРє, РµС‰С‘)
                    HStack(spacing: 8) {
                        tgProfileBtn(asset: "TgProfileCall", title: "Р·РІРѕРЅРѕРє") {
                            alertMessage = "РђСѓРґРёРѕР·РІРѕРЅРєРё (WebRTC) РїРѕСЏРІСЏС‚СЃСЏ РІ СЃР»РµРґСѓСЋС‰РµРј РѕР±РЅРѕРІР»РµРЅРёРё Pulse."
                        }
                        tgProfileBtn(system: "video.fill", title: "РІРёРґРµРѕ") {
                            alertMessage = "Р’РёРґРµРѕР·РІРѕРЅРєРё (WebRTC) РїРѕСЏРІСЏС‚СЃСЏ РІ СЃР»РµРґСѓСЋС‰РµРј РѕР±РЅРѕРІР»РµРЅРёРё Pulse."
                        }
                        tgProfileBtn(
                            asset: isMuted ? nil : "TgProfileMute",
                            system: isMuted ? "bell.slash.fill" : nil,
                            title: isMuted ? "РІС‹РєР»." : "Р·РІСѓРє"
                        ) {
                            isMuted.toggle()
                            UserDefaults.standard.set(isMuted, forKey: muteKey)
                        }
                        tgProfileBtn(asset: "TgProfileSearch", title: "РїРѕРёСЃРє") {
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
                                Label("РЎРєРѕРїРёСЂРѕРІР°С‚СЊ @\(username)", systemImage: "doc.on.doc")
                            }
                            if let onClearHistory = onClearHistory {
                                Button(role: .destructive) {
                                    onClearHistory()
                                } label: {
                                    Label("РЈРґР°Р»РёС‚СЊ РїРµСЂРµРїРёСЃРєСѓ", systemImage: "trash")
                                }
                            }
                            Button(role: isBlocked ? nil : .destructive) {
                                isBlocked.toggle()
                                UserDefaults.standard.set(isBlocked, forKey: blockKey)
                            } label: {
                                Label(isBlocked ? "Р Р°Р·Р±Р»РѕРєРёСЂРѕРІР°С‚СЊ" : "Р—Р°Р±Р»РѕРєРёСЂРѕРІР°С‚СЊ", systemImage: isBlocked ? "hand.raised.slash" : "hand.raised")
                            }
                        } label: {
                            VStack(spacing: 5) {
                                Image("TgProfileMore")
                                    .renderingMode(.template)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 22, height: 22)
                                Text("РµС‰С‘").font(.system(size: 11))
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
                                    Text(copied ? "СЃРєРѕРїРёСЂРѕРІР°РЅРѕ!" : "РёРјСЏ РїРѕР»СЊР·РѕРІР°С‚РµР»СЏ")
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

                        let shownBio = (liveProfile?.bio.isEmpty == false) ? (liveProfile?.bio ?? bio) : bio
                        if !shownBio.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Рѕ СЃРµР±Рµ")
                                    .font(.system(size: 13))
                                    .foregroundColor(.tgTextSecondaryDark)
                                Text(shownBio)
                                    .font(.system(size: 16))
                                    .foregroundColor(.tgTextPrimaryDark)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            Divider().background(Color.tgDividerDark).padding(.leading, 18)
                        }

                        Button(action: onMessage) {
                            Text("РќР°РїРёСЃР°С‚СЊ СЃРѕРѕР±С‰РµРЅРёРµ")
                                .font(.system(size: 16))
                                .foregroundColor(.tgAccentLight)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 14)
                        }

                        Divider().background(Color.tgDividerDark).padding(.leading, 18)

                        Button {
                            isBlocked.toggle()
                            UserDefaults.standard.set(isBlocked, forKey: blockKey)
                        } label: {
                            Text(isBlocked ? "Р Р°Р·Р±Р»РѕРєРёСЂРѕРІР°С‚СЊ" : "Р—Р°Р±Р»РѕРєРёСЂРѕРІР°С‚СЊ")
                                .font(.system(size: 16))
                                .foregroundColor(isBlocked ? .tgAccentLight : .tgDestructive)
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
                    .foregroundColor(.tgTextPrimaryDark)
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
            Button("РћРљ", role: .cancel) {}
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
    @Binding var menuStyleRaw: String
    @AppStorage("pulse_color_scheme") private var colorSchemeRaw: String = "dark"
    @State private var showEditProfile = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.tgCanvasDark.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    // Top Bar: QR (left) | РР·Рј. (right) вЂ” matches photo_25
                    HStack {
                        Button {} label: {
                            Image(systemName: "qrcode")
                                .font(.system(size: 17))
                                .foregroundColor(.tgTextPrimaryDark)
                                .tgGlassCircle(size: 38)
                        }
                        Spacer()
                        Button { showEditProfile = true } label: {
                            Text("РР·Рј.")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.tgTextPrimaryDark)
                                .padding(.horizontal, 16)
                                .frame(height: 38)
                                .tgGlassPill()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)

                    // Centered 96pt Avatar + Name + @username вЂў email (matches photo_25)
                    VStack(spacing: 8) {
                        if let data = mesh.myAvatarPhotoData, let img = UIImage(data: data) {
                            Image(uiImage: img).resizable().scaledToFill().frame(width: 96, height: 96).clipShape(Circle())
                        } else {
                            TgMonogramAvatar(name: mesh.myName, size: 96)
                        }
                        HStack(spacing: 5) {
                            Text(mesh.myName)
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.tgTextPrimaryDark)
                            if mesh.myUsername.lowercased() == "pulse_creator" {
                                Image(systemName: "checkmark.seal.fill").foregroundColor(.tgAccent)
                            }
                        }
                        if !mesh.myUsername.isEmpty {
                            Text("@\(mesh.myUsername) вЂў \(auth.email)")
                                .font(.system(size: 14))
                                .foregroundColor(.tgTextSecondaryDark)
                        }
                    }
                    .padding(.bottom, 4)

                    // Card 1: РР·РјРµРЅРёС‚СЊ С„РѕС‚РѕРіСЂР°С„РёСЋ / РїСЂРѕС„РёР»СЊ (26pt radius вЂ” matches photo_25)
                    Button { showEditProfile = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "camera.badge.ellipsis")
                                .font(.system(size: 20))
                                .foregroundColor(.tgAccentLight)
                                .frame(width: 29)
                            Text("РР·РјРµРЅРёС‚СЊ С„РѕС‚РѕРіСЂР°С„РёСЋ Рё РїСЂРѕС„РёР»СЊ")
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

                    // Card 2: РњРѕР№ РїСЂРѕС„РёР»СЊ (matches photo_25)
                    Button { showEditProfile = true } label: {
                        HStack(spacing: 14) {
                            TgSettingsIcon(systemName: "person.crop.circle.fill", color: .red)
                            Text("РњРѕР№ РїСЂРѕС„РёР»СЊ")
                                .font(.system(size: 16))
                                .foregroundColor(.tgTextPrimaryDark)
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

                    // Card 3: РћС„РѕСЂРјР»РµРЅРёРµ Рё РњРµРЅСЋ
                    VStack(spacing: 0) {
                        HStack(spacing: 14) {
                            TgSettingsIcon(systemName: "paintbrush.fill", color: .purple)
                            Text("РўРµРјР°").font(.system(size: 16)).foregroundColor(.tgTextPrimaryDark)
                            Spacer()
                            Picker("", selection: $colorSchemeRaw) {
                                Text("РўС‘РјРЅР°СЏ").tag("dark")
                                Text("РЎРІРµС‚Р»Р°СЏ").tag("light")
                                Text("РЎРёСЃС‚РµРјРЅР°СЏ").tag("system")
                            }
                            .tint(.tgTextSecondaryDark)
                        }
                        .padding(.horizontal, 18).padding(.vertical, 10)

                        Divider().background(Color.tgDividerDark).padding(.leading, 60)

                        HStack(spacing: 14) {
                            TgSettingsIcon(systemName: "rectangle.dock", color: .tgAccent)
                            Text("РњРµРЅСЋ").font(.system(size: 16)).foregroundColor(.tgTextPrimaryDark)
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

                    // Card 4: РћР±Р»Р°С‡РЅС‹Р№ Р±СЌРєР°Рї (Zero-Knowledge)
                    VStack(spacing: 0) {
                        Button {
                            if let data = mesh.exportHistoryData() {
                                auth.uploadEncryptedBackup(historyData: data)
                            }
                        } label: {
                            HStack(spacing: 14) {
                                TgSettingsIcon(systemName: "icloud.and.arrow.up.fill", color: .tgOnline)
                                Text("РЎРѕС…СЂР°РЅРёС‚СЊ Р±СЌРєР°Рї РІ РѕР±Р»Р°РєРѕ").font(.system(size: 16)).foregroundColor(.tgTextPrimaryDark)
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
                                Text("Р’РѕСЃСЃС‚Р°РЅРѕРІРёС‚СЊ РёР· Р±СЌРєР°РїР°").font(.system(size: 16)).foregroundColor(.tgTextPrimaryDark)
                                Spacer()
                            }
                            .padding(.horizontal, 18).padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)
                    }
                    .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .padding(.horizontal, 16)

                    // Card 5: Р’С‹С…РѕРґ
                    if auth.isAuthenticated {
                        Button {
                            auth.logout()
                        } label: {
                            HStack(spacing: 14) {
                                TgSettingsIcon(systemName: "rectangle.portrait.and.arrow.right", color: .tgDestructive)
                                Text("Р’С‹Р№С‚Рё РёР· Р°РєРєР°СѓРЅС‚Р°")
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
                                Text("Р’С‹Р±СЂР°С‚СЊ С„РѕС‚Рѕ").font(.subheadline).foregroundColor(.tgAccentLight)
                            }
                        }
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }

                Section("Р”Р°РЅРЅС‹Рµ РїСЂРѕС„РёР»СЏ") {
                    TextField("РРјСЏ", text: $nameInput)
                    HStack {
                        Text("@").foregroundColor(.tgTextSecondaryDark)
                        TextField("username", text: $usernameInput)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                    TextField("Рћ СЃРµР±Рµ", text: $bioInput)
                }
                .listRowBackground(Color.tgSurface1Dark)

                if let err = errorMsg {
                    Section { Text(err).foregroundColor(.tgDestructive).font(.footnote) }
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.tgCanvasDark)
            .navigationTitle("РР·РјРµРЅРёС‚СЊ РїСЂРѕС„РёР»СЊ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("РћС‚РјРµРЅР°") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Р“РѕС‚РѕРІРѕ") {
                        let clean = usernameInput.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
                        mesh.myName = nameInput
                        mesh.myUsername = clean
                        mesh.myBio = bioInput
                        auth.syncProfile(username: clean, displayName: nameInput, bio: bioInput, avatar: mesh.myAvatar) { newTok in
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
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundColor(.tgTextPrimaryDark)
                    }

                    Text(isRegisterMode ? "Р РµРіРёСЃС‚СЂР°С†РёСЏ РІ Pulse" : "Р’С…РѕРґ РІ Pulse")
                        .font(.title2.bold())
                        .foregroundColor(.tgTextPrimaryDark)

                    Picker("", selection: $isRegisterMode) {
                        Text("Р РµРіРёСЃС‚СЂР°С†РёСЏ").tag(true)
                        Text("Р’С…РѕРґ").tag(false)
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

                        SecureField("РџР°СЂРѕР»СЊ (РјРёРЅ. 6 СЃРёРјРІРѕР»РѕРІ)", text: $password)
                            .padding(14)
                            .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundColor(.tgTextPrimaryDark)

                        if isRegisterMode {
                            HStack(spacing: 10) {
                                TextField("РљРѕРґ (6 С†РёС„СЂ)", text: $code)
                                    .keyboardType(.numberPad)
                                    .padding(14)
                                    .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .foregroundColor(.tgTextPrimaryDark)

                                Button {
                                    auth.sendVerificationCode(email: email)
                                } label: {
                                    Text("РљРѕРґ")
                                        .font(.subheadline.bold())
                                        .foregroundColor(.tgTextPrimaryDark)
                                        .padding(.horizontal, 16).padding(.vertical, 14)
                                        .background(Color.tgAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                .disabled(auth.isLoading || !email.contains("@"))
                            }

                            TextField("@username", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(14)
                                .background(Color.tgSurface1Dark, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .foregroundColor(.tgTextPrimaryDark)

                            TextField("РРјСЏ", text: $displayName)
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
                            else { Text(isRegisterMode ? "РЎРѕР·РґР°С‚СЊ Р°РєРєР°СѓРЅС‚" : "Р’РѕР№С‚Рё").font(.headline).foregroundColor(.tgTextPrimaryDark) }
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

