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
                // Floating rounded capsule bottom bar (v1.0 style, works on iOS 16+)
                ZStack(alignment: .bottom) {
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
                    .padding(.bottom, 74)

                    HStack(spacing: 4) {
                        ForEach(AppTab.allCases, id: \.self) { tab in
                            Button {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                                    selectedTab = tab
                                }
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: tab.icon)
                                        .font(.system(size: 18, weight: .semibold))
                                    Text(tab.title)
                                        .font(.tgTabLabel)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .foregroundColor(selectedTab == tab ? .white : .tgTextSecondaryDark)
                                .background(
                                    Group {
                                        if selectedTab == tab {
                                            Capsule().fill(Color.tgAccent.opacity(0.28))
                                        }
                                    }
                                )
                            }
                        }
                    }
                    .padding(6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(.ultraThinMaterial)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                            )
                            .shadow(color: Color.black.opacity(0.45), radius: 18, x: 0, y: 8)
                    )
                    .padding(.horizontal, 18)
                    .padding(.bottom, 8)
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
    @ObservedObject var nfc: NFCManager
    var onCreateGroup: () -> Void
    @State private var openedRoom: ChatRoom?

    private var pulsePeers: [PeerDevice] {
        mesh.nearbyPeers.filter { $0.hasPulseApp }
    }

    private var otherPeers: [PeerDevice] {
        mesh.nearbyPeers.filter { !$0.hasPulseApp }
    }

    var body: some View {
        List {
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
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onCreateGroup) {
                    Image(systemName: "square.and.pencil")
                }
            }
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

    var body: some View {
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
        .navigationTitle("Чаты")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onCreateGroup) {
                    Image(systemName: "square.and.pencil")
                }
            }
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

struct ChatDetailView: View {
    @EnvironmentObject var mesh: MeshManager
    let room: ChatRoom

    @State private var inputText: String = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedTTL: TTLOption = .off

    var messages: [ChatMessage] {
        mesh.messagesByChat[room.id] ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(messages) { msg in
                            MessageBubble(msg: msg)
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

    var body: some View {
        HStack {
            if msg.isFromMe { Spacer(minLength: 60) }

            VStack(alignment: msg.isFromMe ? .trailing : .leading, spacing: 3) {
                if !msg.isFromMe {
                    Text(msg.senderName)
                        .font(.tgGroupSender)
                        .foregroundColor(TgSenderColor.forSender(msg.senderId))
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

struct SettingsView: View {
    @EnvironmentObject var mesh: MeshManager
    @Binding var menuStyleRaw: String
    @State private var avatarPickerItem: PhotosPickerItem?
    let avatars = ["⚡️", "🦊", "🚀", "🎧", "👾", "🌊", "🔥", "🌙"]

    var body: some View {
        List {
            Section("Профиль") {
                HStack(spacing: 14) {
                    PhotosPicker(selection: $avatarPickerItem, matching: .images) {
                        if let data = mesh.myAvatarPhotoData, let img = UIImage(data: data) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 60, height: 60)
                                .clipShape(Circle())
                        } else {
                            Text(mesh.myAvatar)
                                .font(.system(size: 30))
                                .frame(width: 60, height: 60)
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

                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Имя", text: $mesh.myName)
                            .font(.tgContactName)
                        TextField("@юзернейм", text: $mesh.myUsername)
                            .font(.tgMessagePreview)
                            .foregroundColor(.tgAccentLight)
                            .textInputAutocapitalization(.never)
                        usernameStatusView
                    }
                }
                .padding(.vertical, 4)

                TextField("О себе (описание)", text: $mesh.myBio)
                    .font(.tgMessagePreview)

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
                Text("ID: \(mesh.myId)")
                    .font(.caption)
                    .foregroundColor(.tgTextSecondaryDark)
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
        }
        .scrollContentBackground(.hidden)
        .background(Color.tgCanvasDark)
        .navigationTitle("Настройки")
    }

    @ViewBuilder
    private var usernameStatusView: some View {
        let clean = mesh.myUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        if !clean.isEmpty {
            let valid = clean.count >= 4 && clean.range(of: "^[a-z0-9_]+$", options: .regularExpression) != nil
            let taken = mesh.nearbyPeers.contains { $0.username.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased() == clean }
            if !valid {
                Text("От 4 символов: латиница, цифры, _")
                    .font(.caption2)
                    .foregroundColor(.orange)
            } else if taken {
                Text("✗ @\(clean) занят рядом")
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
