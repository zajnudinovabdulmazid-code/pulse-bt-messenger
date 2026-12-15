import SwiftUI
import PhotosUI

enum AppTab: Int, CaseIterable {
    case radar, chats, global, settings

    var title: String {
        switch self {
        case .radar: return "Рядом"
        case .chats: return "Чаты"
        case .global: return "Эфир"
        case .settings: return "Настройки"
        }
    }

    var icon: String {
        switch self {
        case .radar: return "dot.radiowaves.left.and.right"
        case .chats: return "bubble.left.and.bubble.right.fill"
        case .global: return "antenna.radiowaves.left.and.right"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var mesh: MeshManager
    @StateObject var nfc = NFCManager()
    @AppStorage("pulse_menu_style") private var menuStyleRaw: String = MenuStyleOption.liquidGlass.rawValue
    @State private var selectedTab: AppTab = .chats
    @State private var showCreateGroup = false

    private var menuStyle: MenuStyleOption {
        MenuStyleOption(rawValue: menuStyleRaw) ?? .liquidGlass
    }

    var body: some View {
        Group {
            if menuStyle == .liquidGlass {
                // Native SwiftUI TabView compiled with iOS 26 SDK -> true floating rounded Liquid Glass tab bar
                TabView(selection: $selectedTab) {
                    NavigationStack {
                        RadarView(nfc: nfc, onCreateGroup: { showCreateGroup = true })
                    }
                    .tabItem { Label(AppTab.radar.title, systemImage: AppTab.radar.icon) }
                    .tag(AppTab.radar)

                    NavigationStack {
                        ChatsListView(onCreateGroup: { showCreateGroup = true })
                    }
                    .tabItem { Label(AppTab.chats.title, systemImage: AppTab.chats.icon) }
                    .tag(AppTab.chats)

                    NavigationStack {
                        ChatDetailView(room: globalRoom)
                    }
                    .tabItem { Label(AppTab.global.title, systemImage: AppTab.global.icon) }
                    .tag(AppTab.global)

                    NavigationStack {
                        SettingsView(menuStyleRaw: $menuStyleRaw)
                    }
                    .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.icon) }
                    .tag(AppTab.settings)
                }
                .tint(.tgAccent)
            } else {
                // Android v1 Material 3 NavigationBar style (flat full-width bar + pill indicator around active icon)
                VStack(spacing: 0) {
                    Group {
                        switch selectedTab {
                        case .radar:
                            NavigationStack { RadarView(nfc: nfc, onCreateGroup: { showCreateGroup = true }) }
                        case .chats:
                            NavigationStack { ChatsListView(onCreateGroup: { showCreateGroup = true }) }
                        case .global:
                            NavigationStack { ChatDetailView(room: globalRoom) }
                        case .settings:
                            NavigationStack { SettingsView(menuStyleRaw: $menuStyleRaw) }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    HStack(spacing: 0) {
                        ForEach(AppTab.allCases, id: \.self) { tab in
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    selectedTab = tab
                                }
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: tab.icon)
                                        .font(.system(size: 20, weight: .regular))
                                    Text(tab.title)
                                        .font(.system(size: 11, weight: selectedTab == tab ? .semibold : .regular))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.top, 10)
                                .padding(.bottom, 8)
                                .foregroundColor(selectedTab == tab ? Color(red: 0.31, green: 0.525, blue: 1.0) : Color(red: 0.55, green: 0.59, blue: 0.66))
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
        }
        .preferredColorScheme(.dark)
    }

    private var globalRoom: ChatRoom {
        ChatRoom(
            id: "global",
            title: "Общий эфир",
            avatar: "📡",
            isGroup: true,
            memberIds: [],
            lastMessageText: "",
            lastMessageDate: Date(),
            supportsPhotos: true
        )
    }
}

struct RadarView: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var updater: UpdateChecker
    @ObservedObject var nfc: NFCManager
    var onCreateGroup: () -> Void
    @State private var openedRoom: ChatRoom?
    @State private var inspectedPeer: PeerDevice?
    @State private var searchQuery: String = ""

    private var pulsePeers: [PeerDevice] {
        mesh.nearbyPeers.filter { $0.hasPulseApp }
    }

    private var otherPeers: [PeerDevice] {
        mesh.nearbyPeers.filter { !$0.hasPulseApp }
    }

    private var cleanSearch: String {
        searchQuery.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
    }

    private var globalMatches: [String] {
        guard !cleanSearch.isEmpty else { return [] }
        return updater.globalTakenUsernames.filter { $0.contains(cleanSearch) }.sorted()
    }

    var body: some View {
        List {
            if !cleanSearch.isEmpty {
                Section("Поиск по @юзернейму") {
                    if globalMatches.isEmpty {
                        Text("Пользователь @\(cleanSearch) не найден")
                            .font(.tgMessagePreview)
                            .foregroundColor(.tgTextSecondaryDark)
                    } else {
                        ForEach(globalMatches, id: \.self) { uname in
                            let nearbyMatch = mesh.nearbyPeers.first {
                                $0.username.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased() == uname
                            }
                            HStack(spacing: 12) {
                                Button {
                                    if let p = nearbyMatch {
                                        inspectedPeer = p
                                    } else {
                                        inspectedPeer = PeerDevice(
                                            id: "db_\(uname)",
                                            name: uname == "pulse" ? "Pulse ✓" : "@\(uname)",
                                            username: uname,
                                            bio: uname == "pulse" ? "Официальный сервисный канал Pulse" : "Пользователь Pulse (вне радиуса Bluetooth)",
                                            avatar: uname == "pulse" ? "💠" : "👤",
                                            transport: .ble,
                                            isConnected: false,
                                            lastSeen: Date()
                                        )
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        Text(nearbyMatch?.avatar ?? (uname == "pulse" ? "💠" : "👤"))
                                            .font(.system(size: 22))
                                            .frame(width: 42, height: 42)
                                            .background(Color.tgSurface2Dark)
                                            .clipShape(Circle())
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 4) {
                                                Text("@\(uname)")
                                                    .font(.tgContactName)
                                                    .foregroundColor(.tgTextPrimaryDark)
                                                if updater.verifiedUsernames.contains(uname) {
                                                    Image(systemName: "checkmark.seal.fill")
                                                        .font(.caption)
                                                        .foregroundColor(.tgAccent)
                                                }
                                            }
                                            Text(nearbyMatch != nil ? "Рядом • Можно написать" : "Нажми, чтобы открыть профиль")
                                                .font(.caption)
                                                .foregroundColor(nearbyMatch != nil ? .tgOnlineGreen : .tgTextSecondaryDark)
                                        }
                                    }
                                }
                                Spacer()
                                if let peer = nearbyMatch {
                                    Button("Написать") {
                                        openedRoom = mesh.openDirectChat(with: peer)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.tgAccent)
                                    .controlSize(.small)
                                } else if uname != "pulse" {
                                    Button("Онлайн") {
                                        openedRoom = mesh.openOnlineChat(username: uname)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.tgAccent)
                                    .controlSize(.small)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                .listRowBackground(Color.tgSurface1Dark)
            }
            Section {
                Button {
                    nfc.startScan()
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "wave.3.right.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.tgAccent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Добавить по NFC")
                                .font(.tgContactName)
                                .foregroundColor(.tgAccent)
                            Text(nfc.lastStatus.isEmpty ? "Поднеси iPhone к устройству Pulse" : nfc.lastStatus)
                                .font(.tgMessagePreview)
                                .foregroundColor(.tgTextSecondaryDark)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("С приложением Pulse (\(pulsePeers.count))") {
                if pulsePeers.isEmpty {
                    Text("Ищем устройства с Pulse по Multipeer и BLE...")
                        .font(.tgMessagePreview)
                        .foregroundColor(.tgTextSecondaryDark)
                        .padding(.vertical, 12)
                } else {
                    ForEach(pulsePeers) { peer in
                        Button {
                            openedRoom = mesh.openDirectChat(with: peer)
                        } label: {
                            HStack(spacing: 12) {
                                ZStack(alignment: .bottomTrailing) {
                                    Text(peer.avatar)
                                        .font(.system(size: 24))
                                        .frame(width: 46, height: 46)
                                        .background(Color.tgSurface2Dark)
                                        .clipShape(Circle())
                                    if peer.isConnected {
                                        Circle()
                                            .fill(Color.tgOnlineGreen)
                                            .frame(width: 12, height: 12)
                                            .overlay(Circle().stroke(Color.tgSurface1Dark, lineWidth: 2))
                                    }
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(peer.name)
                                            .font(.tgContactName)
                                            .foregroundColor(.tgTextPrimaryDark)
                                        if !peer.username.isEmpty {
                                            Text("@\(peer.username.trimmingCharacters(in: CharacterSet(charactersIn: "@")))")
                                                .font(.caption)
                                                .foregroundColor(.tgAccentLight)
                                        }
                                    }
                                    Text(!peer.bio.isEmpty ? peer.bio : "🔒 \(peer.transport.rawValue)")
                                        .font(.tgMessagePreview)
                                        .foregroundColor(.tgTextSecondaryDark)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            if !otherPeers.isEmpty {
                Section("Другие Bluetooth рядом (\(otherPeers.count))") {
                    ForEach(otherPeers) { peer in
                        HStack(spacing: 12) {
                            Text(peer.avatar)
                                .font(.system(size: 22))
                                .frame(width: 42, height: 42)
                                .background(Color.tgSurface2Dark.opacity(0.6))
                                .clipShape(Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(peer.name)
                                    .font(.tgMessagePreview)
                                    .foregroundColor(.tgTextSecondaryDark)
                                Text("Нет приложения Pulse")
                                    .font(.caption)
                                    .foregroundColor(.tgTextSecondaryDark.opacity(0.7))
                            }
                            Spacer()
                        }
                        .padding(.vertical, 2)
                    }
                }
                .listRowBackground(Color.tgSurface1Dark)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.tgCanvasDark)
        .navigationTitle("Рядом")
        .searchable(text: $searchQuery, prompt: "Поиск по @юзернейму")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onCreateGroup) {
                    Image(systemName: "square.and.pencil")
                }
            }
        }
        .sheet(item: $inspectedPeer) { peer in
            PeerProfileSheet(peer: peer)
        }
        .navigationDestination(isPresented: Binding(
            get: { openedRoom != nil },
            set: { if !$0 { openedRoom = nil } }
        )) {
            if let room = openedRoom {
                ChatDetailView(room: room)
            }
        }
    }
}

struct ChatsListView: View {
    @EnvironmentObject var mesh: MeshManager
    var onCreateGroup: () -> Void
    @State private var openedRoom: ChatRoom?
    @State private var showCreateStory = false
    @State private var viewingStory: PulseStory?

    var body: some View {
        VStack(spacing: 0) {
            // Telegram-style Stories bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    Button {
                        showCreateStory = true
                    } label: {
                        VStack(spacing: 5) {
                            ZStack(alignment: .bottomTrailing) {
                                Text(mesh.myAvatar)
                                    .font(.system(size: 26))
                                    .frame(width: 58, height: 58)
                                    .background(Color.tgSurface2Dark)
                                    .clipShape(Circle())
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(.tgAccent)
                                    .background(Circle().fill(Color.tgCanvasDark))
                            }
                            Text("Моя история")
                                .font(.caption2)
                                .foregroundColor(.tgTextSecondaryDark)
                        }
                    }

                    ForEach(mesh.stories) { story in
                        Button {
                            viewingStory = story
                        } label: {
                            VStack(spacing: 5) {
                                Text(story.authorAvatar)
                                    .font(.system(size: 26))
                                    .frame(width: 54, height: 54)
                                    .background(Color.tgSurface2Dark)
                                    .clipShape(Circle())
                                    .padding(3)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(
                                                LinearGradient(colors: [.tgBubbleOutgoingTop, .tgBubbleOutgoingBot, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                                                lineWidth: 2.5
                                            )
                                    )
                                Text(story.authorName)
                                    .font(.caption2)
                                    .foregroundColor(.tgTextPrimaryDark)
                                    .lineLimit(1)
                                    .frame(maxWidth: 64)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .background(Color.tgSurface1Dark)
            Rectangle().fill(Color.tgDividerDark).frame(height: 0.5)

            Group {
                if mesh.rooms.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 42))
                            .foregroundColor(.tgTextSecondaryDark)
                        Text("Нет активных чатов")
                            .font(.tgContactName)
                            .foregroundColor(.tgTextPrimaryDark)
                        Text("Открой вкладку «Рядом» или создай группу")
                            .font(.tgMessagePreview)
                            .foregroundColor(.tgTextSecondaryDark)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.tgCanvasDark)
                } else {
                    List {
                        ForEach(mesh.rooms) { room in
                            Button {
                                openedRoom = room
                            } label: {
                                HStack(spacing: 12) {
                                    Text(room.avatar)
                                        .font(.system(size: 24))
                                        .frame(width: 50, height: 50)
                                        .background(Color.tgSurface2Dark)
                                        .clipShape(Circle())
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(room.title)
                                                .font(.tgContactName)
                                                .foregroundColor(.tgTextPrimaryDark)
                                            Spacer()
                                            Text(room.lastMessageDate, style: .time)
                                                .font(.tgTimestampList)
                                                .foregroundColor(.tgTextSecondaryDark)
                                        }
                                        Text(room.lastMessageText)
                                            .font(.tgMessagePreview)
                                            .foregroundColor(.tgTextSecondaryDark)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowBackground(Color.tgSurface1Dark)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    mesh.deleteRoom(chatId: room.id)
                                } label: {
                                    Label("Удалить", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(Color.tgCanvasDark)
                }
            }
        }
        .background(Color.tgCanvasDark)
        .navigationTitle("Чаты")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onCreateGroup) {
                    Image(systemName: "square.and.pencil")
                }
            }
        }
        .sheet(isPresented: $showCreateStory) {
            CreateStorySheet()
        }
        .fullScreenCover(item: $viewingStory) { story in
            StoryViewerSheet(story: story)
        }
        .navigationDestination(isPresented: Binding(
            get: { openedRoom != nil },
            set: { if !$0 { openedRoom = nil } }
        )) {
            if let room = openedRoom {
                ChatDetailView(room: room)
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
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(photoData == nil ? "Выбрать фото для истории" : "Заменить фото", systemImage: "photo.on.rectangle.angled")
                        .font(.headline)
                        .foregroundColor(.tgAccent)
                }
                .onChange(of: photoItem) { item in
                    Task {
                        if let d = try? await item?.loadTransferable(type: Data.self) {
                            await MainActor.run { photoData = d }
                        }
                    }
                }
                TextField("Подпись или текст истории...", text: $storyText, axis: .vertical)
                    .padding(14)
                    .background(Color.tgSurface1Dark)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal)
                Spacer()
            }
            .padding(.top, 20)
            .background(Color.tgCanvasDark)
            .navigationTitle("Новая история")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Опубликовать") {
                        mesh.postStory(text: storyText, imageData: photoData)
                        dismiss()
                    }
                    .disabled(storyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && photoData == nil)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct StoryViewerSheet: View {
    @Environment(\.dismiss) var dismiss
    let story: PulseStory

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.08, green: 0.14, blue: 0.28), Color.black], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            if let data = story.imageData, let img = UIImage(data: data) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .ignoresSafeArea()
            }

            VStack {
                HStack(spacing: 10) {
                    Text(story.authorAvatar)
                        .font(.title2)
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.15))
                        .clipShape(Circle())
                    VStack(alignment: .leading) {
                        Text(story.authorName).font(.headline).foregroundColor(.white)
                        Text(story.createdAt, style: .time).font(.caption).foregroundColor(.white.opacity(0.7))
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(.white.opacity(0.85))
                    }
                }
                .padding()

                Spacer()

                if !story.text.isEmpty {
                    Text(story.text)
                        .font(.title3.weight(.medium))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(16)
                        .background(Color.black.opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding()
                }
            }
        }
    }
}

struct ChatDetailView: View {
    @EnvironmentObject var mesh: MeshManager
    let room: ChatRoom

    @State private var inputText: String = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedTTL: TTLOption = .off
    @State private var inspectedPeer: PeerDevice?

    var messages: [ChatMessage] {
        mesh.messagesByChat[room.id] ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(messages) { msg in
                            MessageBubble(msg: msg, onTapSender: {
                                if msg.senderId == "pulse_official" {
                                    inspectedPeer = PeerDevice(id: "pulse_official", name: "Pulse ✓", username: "pulse", bio: "Официальный сервисный канал Pulse", avatar: "💠", transport: .multipeer, isConnected: true, lastSeen: Date())
                                } else if let p = mesh.nearbyPeers.first(where: { $0.id == msg.senderId }) {
                                    inspectedPeer = p
                                } else {
                                    inspectedPeer = PeerDevice(id: msg.senderId, name: msg.senderName, username: "", bio: "", avatar: "💬", transport: .ble, isConnected: false, lastSeen: msg.timestamp)
                                }
                            })
                            .id(msg.id)
                        }
                    }
                    .padding(.vertical, 10)
                }
                .onChange(of: messages.count) { _ in
                    if let last = messages.last {
                        withAnimation {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            // Telegram Compose Bar (from DESIGN-swiftui.md)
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
                                    await MainActor.run {
                                        mesh.sendPhoto(data, in: room.id, ttl: selectedTTL)
                                    }
                                }
                            }
                        }
                    }

                    if mesh.voiceAndNotify.isRecording {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color.tgDestructive)
                                .frame(width: 10, height: 10)
                            Text(String(format: "%d:%02d", mesh.voiceAndNotify.recordingSeconds / 60, mesh.voiceAndNotify.recordingSeconds % 60))
                                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                .foregroundColor(.tgTextPrimaryDark)
                            Spacer()
                            Text("← Свайп для отмены")
                                .font(.caption)
                                .foregroundColor(.tgTextSecondaryDark)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.tgSurface2Dark)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .gesture(
                            DragGesture(minimumDistance: 35)
                                .onEnded { value in
                                    if value.translation.width < -40 {
                                        mesh.voiceAndNotify.cancelRecording()
                                    }
                                }
                        )
                    } else {
                        TextField("Сообщение", text: $inputText, axis: .vertical)
                            .font(.system(size: 16))
                            .foregroundColor(.tgTextPrimaryDark)
                            .lineLimit(1...5)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.tgSurface2Dark)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                            mesh.sendText(inputText, in: room.id, ttl: selectedTTL)
                            inputText = ""
                        } label: {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 21))
                                .foregroundColor(.tgAccent)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.tgSurface1Dark)
            }
        }
        .background(Color.tgCanvasDark)
        .navigationTitle(mesh.crypto.fingerprint(for: room.id).map { "\(room.title) \($0)" } ?? room.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $inspectedPeer) { peer in
            PeerProfileSheet(peer: peer)
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    ForEach(TTLOption.allCases) { option in
                        Button {
                            selectedTTL = option
                        } label: {
                            Label("Таймер: \(option.label)", systemImage: selectedTTL == option ? "checkmark" : "timer")
                        }
                    }
                } label: {
                    Image(systemName: selectedTTL == .off ? "timer" : "timer.circle.fill")
                        .foregroundColor(selectedTTL == .off ? .tgTextSecondaryDark : .orange)
                }

                Button {
                    mesh.clearChat(chatId: room.id)
                } label: {
                    Image(systemName: "trash")
                        .foregroundColor(.tgDestructive)
                }
            }
        }
    }
}

struct MessageBubble: View {
    @EnvironmentObject var mesh: MeshManager
    let msg: ChatMessage
    var onTapSender: (() -> Void)? = nil

    private var senderAvatar: String {
        if msg.senderId == "pulse_official" { return "💠" }
        return mesh.nearbyPeers.first(where: { $0.id == msg.senderId })?.avatar ?? "💬"
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            if msg.isFromMe {
                Spacer(minLength: 60)
            } else {
                Button {
                    onTapSender?()
                } label: {
                    Text(senderAvatar)
                        .font(.system(size: 16))
                        .frame(width: 30, height: 30)
                        .background(Color.tgSurface2Dark)
                        .clipShape(Circle())
                }
            }

            VStack(alignment: msg.isFromMe ? .trailing : .leading, spacing: 3) {
                if !msg.isFromMe {
                    Button {
                        onTapSender?()
                    } label: {
                        Text(msg.senderName)
                            .font(.tgGroupSender)
                            .foregroundColor(TgSenderColor.forSender(msg.senderId))
                    }
                }

                if let data = msg.imageData, let uiImg = UIImage(data: data) {
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: 220, maxHeight: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else if let audio = msg.audioData {
                    Button {
                        mesh.voiceAndNotify.playAudio(audio, messageId: msg.id)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: mesh.voiceAndNotify.playingMessageId == msg.id ? "stop.circle.fill" : "play.circle.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.white)
                            Text("Голосовое сообщение")
                                .font(.tgBubbleBody)
                                .foregroundColor(.white)
                        }
                        .padding(.vertical, 2)
                    }
                } else {
                    Text(msg.text)
                        .font(.tgBubbleBody)
                        .foregroundColor(.tgTextPrimaryDark)
                }

                HStack(spacing: 3) {
                    if msg.ttlSeconds > 0 {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 9))
                            .foregroundColor(.orange)
                    }
                    Text(msg.timestamp, style: .time)
                        .font(.tgTimestampBubble)
                        .foregroundColor(msg.isFromMe ? .white.opacity(0.75) : .tgTextSecondaryDark)
                    if msg.isFromMe {
                        Text(msg.status == .delivered ? "✓✓" : "✓")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                    }
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(
                Group {
                    if msg.isFromMe {
                        UnevenRoundedRectangle(
                            topLeadingRadius: 17,
                            bottomLeadingRadius: 17,
                            bottomTrailingRadius: 6,
                            topTrailingRadius: 17
                        )
                        .fill(LinearGradient(colors: [.tgBubbleOutgoingTop, .tgBubbleOutgoingBot], startPoint: .top, endPoint: .bottom))
                    } else {
                        UnevenRoundedRectangle(
                            topLeadingRadius: 17,
                            bottomLeadingRadius: 6,
                            bottomTrailingRadius: 17,
                            topTrailingRadius: 17
                        )
                        .fill(Color.tgBubbleIncomingDark)
                    }
                }
            )

            if !msg.isFromMe { Spacer(minLength: 60) }
        }
        .padding(.horizontal, 10)
    }
}

struct CreateGroupSheet: View {
    @EnvironmentObject var mesh: MeshManager
    @Environment(\.dismiss) var dismiss
    @State private var groupName: String = ""
    @State private var selectedIds: Set<String> = []
    var onCreated: (ChatRoom) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("Название") {
                    TextField("Название группы", text: $groupName)
                }
                Section("Участники рядом") {
                    ForEach(mesh.nearbyPeers) { peer in
                        Button {
                            if selectedIds.contains(peer.id) { selectedIds.remove(peer.id) }
                            else { selectedIds.insert(peer.id) }
                        } label: {
                            HStack {
                                Text(peer.avatar)
                                Text(peer.name).foregroundColor(.tgTextPrimaryDark)
                                Spacer()
                                Image(systemName: selectedIds.contains(peer.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(selectedIds.contains(peer.id) ? .tgAccent : .tgTextSecondaryDark)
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
                        dismiss()
                        onCreated(room)
                    }
                    .disabled(selectedIds.isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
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
                        Text(peer.avatar)
                            .font(.system(size: 56))
                            .frame(width: 96, height: 96)
                            .background(Color.tgSurface2Dark)
                            .clipShape(Circle())
                        Text(peer.name)
                            .font(.title2.bold())
                            .foregroundColor(.tgTextPrimaryDark)
                        if !peer.username.isEmpty {
                            Text("@\(peer.username.trimmingCharacters(in: CharacterSet(charactersIn: "@")))")
                                .font(.subheadline)
                                .foregroundColor(.tgAccentLight)
                        }
                        if !peer.bio.isEmpty {
                            Text(peer.bio)
                                .font(.body)
                                .foregroundColor(.tgTextSecondaryDark)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .listRowBackground(Color.tgSurface1Dark)

                Section("Информация") {
                    HStack {
                        Text("Канал")
                        Spacer()
                        Text(peer.id == "pulse_official" ? "Официальный канал" : peer.transport.rawValue)
                            .foregroundColor(.tgTextSecondaryDark)
                    }
                    if let fp = mesh.crypto.fingerprint(for: peer.id) {
                        HStack {
                            Text("Рукопожатие ECDH")
                            Spacer()
                            Text(fp)
                        }
                    }
                }
                .listRowBackground(Color.tgSurface1Dark)
            }
            .scrollContentBackground(.hidden)
            .background(Color.tgCanvasDark)
            .navigationTitle("Профиль")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct EditProfileSheet: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var updater: UpdateChecker
    @Environment(\.dismiss) var dismiss
    @State private var avatarPickerItem: PhotosPickerItem?
    @State private var draftName: String = ""
    @State private var draftUsername: String = ""
    @State private var draftBio: String = ""
    @State private var newExtraUsername: String = ""
    let avatars = ["⚡️", "🦊", "🚀", "🎧", "👾", "🌊", "🔥", "🌙"]

    private var cleanDraftUser: String {
        draftUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
    }

    private var cleanCurrentUser: String {
        mesh.myUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
    }

    private var canSaveUsername: Bool {
        if cleanDraftUser.isEmpty || cleanDraftUser == cleanCurrentUser { return true }
        let valid = cleanDraftUser.count >= 4 && cleanDraftUser.range(of: "^[a-z0-9_]+$", options: .regularExpression) != nil
        let globalTaken = updater.globalTakenUsernames.contains(cleanDraftUser)
        let localTaken = mesh.nearbyPeers.contains { $0.username.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased() == cleanDraftUser }
        return valid && cleanDraftUser != "pulse" && !globalTaken && !localTaken
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Аватарка") {
                    HStack(spacing: 14) {
                        PhotosPicker(selection: $avatarPickerItem, matching: .images) {
                            if let data = mesh.myAvatarPhotoData, let img = UIImage(data: data) {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 64, height: 64)
                                    .clipShape(Circle())
                            } else {
                                Text(mesh.myAvatar)
                                    .font(.system(size: 32))
                                    .frame(width: 64, height: 64)
                                    .background(Color.tgSurface2Dark)
                                    .clipShape(Circle())
                            }
                        }
                        .onChange(of: avatarPickerItem) { item in
                            Task {
                                if let data = try? await item?.loadTransferable(type: Data.self) {
                                    await MainActor.run { mesh.myAvatarPhotoData = data }
                                }
                            }
                        }
                        Text("Нажми на фото, чтобы выбрать из галереи")
                            .font(.caption)
                            .foregroundColor(.tgTextSecondaryDark)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(avatars, id: \.self) { emoji in
                                Button {
                                    mesh.myAvatarPhotoData = nil
                                    mesh.myAvatar = emoji
                                } label: {
                                    Text(emoji)
                                        .font(.title2)
                                        .padding(8)
                                        .background(mesh.myAvatar == emoji && mesh.myAvatarPhotoData == nil ? Color.tgAccent.opacity(0.35) : Color.tgSurface2Dark)
                                        .clipShape(Circle())
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listRowBackground(Color.tgSurface1Dark)

                Section("Имя и @юзернейм") {
                    TextField("Имя", text: $draftName)
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("@юзернейм", text: $draftUsername)
                            .foregroundColor(.tgAccentLight)
                            .textInputAutocapitalization(.never)
                        usernameStatusView
                    }
                }
                .listRowBackground(Color.tgSurface1Dark)

                Section("О себе") {
                    TextField("Описание профиля", text: $draftBio)
                }
                .listRowBackground(Color.tgSurface1Dark)

                if cleanDraftUser == "pulse_creator" || cleanCurrentUser == "pulse_creator" {
                    Section("Дополнительные юзернеймы (до 7)") {
                        ForEach(mesh.extraUsernames, id: \.self) { extra in
                            HStack {
                                Text("@\(extra)")
                                    .foregroundColor(.tgAccentLight)
                                Spacer()
                                Button(role: .destructive) {
                                    mesh.extraUsernames.removeAll { $0 == extra }
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                }
                            }
                        }
                        if mesh.extraUsernames.count < 7 {
                            HStack {
                                TextField("Добавить @юзернейм", text: $newExtraUsername)
                                    .textInputAutocapitalization(.never)
                                Button("Добавить") {
                                    let c = newExtraUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
                                    if c.count >= 4, c != "pulse", !mesh.extraUsernames.contains(c) {
                                        mesh.extraUsernames.append(c)
                                        newExtraUsername = ""
                                    }
                                }
                                .disabled(newExtraUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).count < 4)
                            }
                        }
                    }
                    .listRowBackground(Color.tgSurface1Dark)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.tgCanvasDark)
            .navigationTitle("Редактировать")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                draftName = mesh.myName
                draftUsername = mesh.myUsername
                draftBio = mesh.myBio
                updater.fetchGlobalUsernames()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        mesh.myName = draftName
                        mesh.myUsername = cleanDraftUser
                        mesh.myBio = draftBio
                        updater.claimUsername(cleanDraftUser, deviceId: mesh.myId)
                        mesh.onlineRelay.connect(username: cleanDraftUser)
                        dismiss()
                    }
                    .disabled(!canSaveUsername)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var usernameStatusView: some View {
        let clean = cleanDraftUser
        if !clean.isEmpty {
            let valid = clean.count >= 4 && clean.range(of: "^[a-z0-9_]+$", options: .regularExpression) != nil
            let globalTaken = updater.globalTakenUsernames.contains(clean)
            let localTaken = mesh.nearbyPeers.contains { $0.username.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased() == clean }
            if clean == cleanCurrentUser {
                Text("✓ Твой текущий @юзернейм")
                    .font(.caption2)
                    .foregroundColor(.tgOnlineGreen)
            } else if !valid {
                Text("От 4 символов: латиница, цифры, _")
                    .font(.caption2)
                    .foregroundColor(.orange)
            } else if clean == "pulse" {
                Text("✗ @pulse закреплён за официальным чатом Pulse ✓")
                    .font(.caption2)
                    .foregroundColor(.tgDestructive)
            } else if globalTaken || localTaken {
                Text("✗ @\(clean) уже занят")
                    .font(.caption2)
                    .foregroundColor(.tgDestructive)
            } else {
                Text("✓ @\(clean) свободен")
                    .font(.caption2)
                    .foregroundColor(.tgOnlineGreen)
            }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var mesh: MeshManager
    @EnvironmentObject var updater: UpdateChecker
    @EnvironmentObject var auth: AuthManager
    @Binding var menuStyleRaw: String
    @State private var showEditProfile = false

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    if let data = mesh.myAvatarPhotoData, let img = UIImage(data: data) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 64)
                            .clipShape(Circle())
                    } else {
                        Text(mesh.myAvatar)
                            .font(.system(size: 32))
                            .frame(width: 64, height: 64)
                            .background(Color.tgSurface2Dark)
                            .clipShape(Circle())
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(mesh.myName)
                            .font(.title3.bold())
                            .foregroundColor(.tgTextPrimaryDark)
                        if !mesh.myUsername.isEmpty {
                            let clean = mesh.myUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
                            HStack(spacing: 4) {
                                Text("@\(clean)")
                                    .font(.subheadline)
                                    .foregroundColor(.tgAccentLight)
                                if updater.verifiedUsernames.contains(clean) {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.caption)
                                        .foregroundColor(.tgAccent)
                                }
                            }
                            if !mesh.extraUsernames.isEmpty {
                                Text("Также: " + mesh.extraUsernames.map { "@\($0)" }.joined(separator: ", "))
                                    .font(.caption2)
                                    .foregroundColor(.tgTextSecondaryDark)
                            }
                        }
                        if !mesh.myBio.isEmpty {
                            Text(mesh.myBio)
                                .font(.caption)
                                .foregroundColor(.tgTextSecondaryDark)
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("Оформление") {
                Picker("Тип меню", selection: $menuStyleRaw) {
                    ForEach(MenuStyleOption.allCases) { opt in
                        Text(opt.title).tag(opt.rawValue)
                    }
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("Уведомления и медиа") {
                Toggle("Звук уведомлений", isOn: $mesh.soundEnabled).tint(.tgAccent)
                Toggle("Вибрация (Haptics)", isOn: $mesh.hapticsEnabled).tint(.tgAccent)
                Picker("Качество фото", selection: $mesh.photoQuality) {
                    Text("Эконом (BLE)").tag(0)
                    Text("Стандарт").tag(1)
                    Text("Высокое").tag(2)
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("Приватность и связь") {
                Toggle("Видимость для устройств рядом", isOn: $mesh.isDiscoverable)
                    .tint(.tgAccent)

                Picker("Самоуничтожение", selection: $mesh.defaultTTL) {
                    ForEach(TTLOption.allCases) { opt in
                        Text(opt.label).tag(opt)
                    }
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("Облачный бэкап (Zero-Knowledge)") {
                Button("Создать зашифрованный бэкап") {
                    if let data = mesh.exportHistoryData() {
                        auth.uploadEncryptedBackup(historyData: data)
                    }
                }
                .foregroundColor(.tgAccent)

                Button("Восстановить из бэкапа") {
                    auth.restoreEncryptedBackup { data in
                        mesh.importHistoryData(data)
                    }
                }
                .foregroundColor(.tgAccentLight)

                if !auth.statusMessage.isEmpty {
                    Text(auth.statusMessage)
                        .font(.caption)
                        .foregroundColor(.tgTextSecondaryDark)
                }
            }
            .listRowBackground(Color.tgSurface1Dark)

            Section("Данные и аккаунт") {
                Button("Проверить обновления и сообщения Pulse ✓") {
                    updater.checkSilently(myUsername: mesh.myUsername) { id, text in
                        mesh.deliverOfficialAnnouncement(id: id, text: text)
                    }
                }
                .foregroundColor(.tgAccent)

                Button("Очистить всю историю чатов", role: .destructive) {
                    mesh.clearAllHistory()
                }

                if auth.isAuthenticated {
                    Button("Выйти из аккаунта (\(auth.email))", role: .destructive) {
                        auth.logout()
                    }
                } else {
                    Button("Войти / Создать аккаунт") {
                        auth.isOfflineGuest = false
                    }
                    .foregroundColor(.tgAccent)
                }

                HStack {
                    Text("Версия Pulse")
                    Spacer()
                    Text("3.1.0")
                        .foregroundColor(.tgTextSecondaryDark)
                }
            }
            .listRowBackground(Color.tgSurface1Dark)
        }
        .scrollContentBackground(.hidden)
        .background(Color.tgCanvasDark)
        .navigationTitle("Настройки")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showEditProfile = true
                } label: {
                    Image(systemName: "pencil")
                }
            }
        }
        .sheet(isPresented: $showEditProfile) {
            EditProfileSheet()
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
                    Text("💠")
                        .font(.system(size: 64))
                        .padding(.top, 28)

                    Text("Pulse")
                        .font(.tgLargeTitle)
                        .foregroundColor(.tgTextPrimaryDark)

                    Text("Zero-Knowledge мессенджер • Онлайн + Bluetooth")
                        .font(.subheadline)
                        .foregroundColor(.tgTextSecondaryDark)

                    Picker("", selection: $isRegisterMode) {
                        Text("Регистрация").tag(true)
                        Text("Вход").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)

                    VStack(spacing: 12) {
                        TextField("Email", text: $email)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .padding(14)
                            .background(Color.tgSurface1Dark)
                            .clipShape(RoundedRectangle(cornerRadius: 14))

                        SecureField("Пароль (мин. 6 символов)", text: $password)
                            .padding(14)
                            .background(Color.tgSurface1Dark)
                            .clipShape(RoundedRectangle(cornerRadius: 14))

                        if isRegisterMode {
                            HStack(spacing: 8) {
                                TextField("Код с почты (6 цифр)", text: $emailCode)
                                    .keyboardType(.numberPad)
                                    .padding(14)
                                    .background(Color.tgSurface1Dark)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                Button("Получить код") {
                                    auth.sendVerificationCode(email: email)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.tgAccent)
                                .disabled(!email.contains("@") || auth.isLoading)
                            }

                            TextField("@юзернейм (например: alex_dev)", text: $username)
                                .textInputAutocapitalization(.never)
                                .padding(14)
                                .background(Color.tgSurface1Dark)
                                .clipShape(RoundedRectangle(cornerRadius: 14))

                            TextField("Имя", text: $displayName)
                                .padding(14)
                                .background(Color.tgSurface1Dark)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    .padding(.horizontal)

                    if !auth.statusMessage.isEmpty {
                        Text(auth.statusMessage)
                            .font(.caption)
                            .foregroundColor(.tgDestructive)
                            .padding(.horizontal)
                    }

                    Button {
                        if isRegisterMode {
                            auth.register(
                                email: email,
                                password: password,
                                code: emailCode,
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
                        Text(auth.isLoading ? "Подключение..." : (isRegisterMode ? "Создать аккаунт" : "Войти"))
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(15)
                            .background(Color.tgAccent)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .disabled(auth.isLoading)
                    .padding(.horizontal)

                    Button("Продолжить офлайн (только Bluetooth)") {
                        auth.continueOffline()
                    }
                    .font(.subheadline)
                    .foregroundColor(.tgTextSecondaryDark)
                    .padding(.top, 6)
                }
            }
            .background(Color.tgCanvasDark.ignoresSafeArea())
        }
        .preferredColorScheme(.dark)
    }
}
