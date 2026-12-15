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
    @State private var activeRoom: ChatRoom?
    @State private var showCreateGroup = false

    private var menuStyle: MenuStyleOption {
        MenuStyleOption(rawValue: menuStyleRaw) ?? .liquidGlass
    }

    var body: some View {
        NavigationStack {
            Group {
                if menuStyle == .liquidGlass {
                    // Native SwiftUI TabView: gets true native iOS 26 Liquid Glass tab bar on iOS 26+
                    TabView(selection: $selectedTab) {
                        RadarView(nfc: nfc, onOpenRoom: { activeRoom = $0 }, onCreateGroup: { showCreateGroup = true })
                            .tabItem { Label(AppTab.radar.title, systemImage: AppTab.radar.icon) }
                            .tag(AppTab.radar)

                        ChatsListView(onOpenRoom: { activeRoom = $0 }, onCreateGroup: { showCreateGroup = true })
                            .tabItem { Label(AppTab.chats.title, systemImage: AppTab.chats.icon) }
                            .tag(AppTab.chats)

                        ChatDetailView(room: globalRoom, isEmbedded: true)
                            .tabItem { Label(AppTab.global.title, systemImage: AppTab.global.icon) }
                            .tag(AppTab.global)

                        SettingsView(menuStyleRaw: $menuStyleRaw)
                            .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.icon) }
                            .tag(AppTab.settings)
                    }
                    .tint(.tgAccent)
                } else {
                    // Classic flat bottom panel (Android-style, iOS 16+)
                    VStack(spacing: 0) {
                        ZStack {
                            Color.tgCanvasDark.ignoresSafeArea()
                            switch selectedTab {
                            case .radar:
                                RadarView(nfc: nfc, onOpenRoom: { activeRoom = $0 }, onCreateGroup: { showCreateGroup = true })
                            case .chats:
                                ChatsListView(onOpenRoom: { activeRoom = $0 }, onCreateGroup: { showCreateGroup = true })
                            case .global:
                                ChatDetailView(room: globalRoom, isEmbedded: true)
                            case .settings:
                                SettingsView(menuStyleRaw: $menuStyleRaw)
                            }
                        }

                        VStack(spacing: 0) {
                            Rectangle().fill(Color.tgDividerDark).frame(height: 0.5)
                            HStack(spacing: 0) {
                                ForEach(AppTab.allCases, id: \.self) { tab in
                                    Button {
                                        selectedTab = tab
                                    } label: {
                                        VStack(spacing: 4) {
                                            Image(systemName: tab.icon)
                                                .font(.system(size: 20, weight: .regular))
                                            Text(tab.title)
                                                .font(.tgTabLabel)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.top, 8)
                                        .padding(.bottom, 6)
                                        .foregroundColor(selectedTab == tab ? .tgAccent : .tgTextSecondaryDark)
                                    }
                                }
                            }
                            .background(Color.tgSurface1Dark.ignoresSafeArea(edges: .bottom))
                        }
                    }
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { activeRoom != nil },
                set: { if !$0 { activeRoom = nil } }
            )) {
                if let room = activeRoom {
                    ChatDetailView(room: room, isEmbedded: false)
                }
            }
            .sheet(isPresented: $showCreateGroup) {
                CreateGroupSheet { newRoom in
                    activeRoom = newRoom
                }
            }
            .onAppear {
                nfc.onPeerScanned = { id, name, avatar in
                    mesh.addNFCPeer(id: id, name: name, avatar: avatar)
                }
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
    var onOpenRoom: (ChatRoom) -> Void
    var onCreateGroup: () -> Void

    var body: some View {
        ZStack {
            Color.tgCanvasDark.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text("Рядом")
                        .font(.tgLargeTitle)
                        .foregroundColor(.tgTextPrimaryDark)
                    Spacer()
                    Button(action: onCreateGroup) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 20))
                            .foregroundColor(.tgAccent)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.tgSurface1Dark)
                Rectangle().fill(Color.tgDividerDark).frame(height: 0.5)

                ScrollView {
                    VStack(spacing: 0) {
                        // NFC action row in Telegram style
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
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Color.tgSurface1Dark)
                        }

                        Rectangle().fill(Color.tgDividerDark).frame(height: 0.5)

                        HStack {
                            Text("ЛЮДИ РЯДОМ (\(mesh.nearbyPeers.count))")
                                .font(.system(size: 13))
                                .foregroundColor(.tgTextSecondaryDark)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 18)
                        .padding(.bottom, 8)

                        if mesh.nearbyPeers.isEmpty {
                            Text("Ищем устройства по Multipeer и BLE...")
                                .font(.tgMessagePreview)
                                .foregroundColor(.tgTextSecondaryDark)
                                .padding(.vertical, 36)
                        } else {
                            ForEach(mesh.nearbyPeers) { peer in
                                Button {
                                    onOpenRoom(mesh.openDirectChat(with: peer))
                                } label: {
                                    VStack(spacing: 0) {
                                        HStack(spacing: 12) {
                                            ZStack(alignment: .bottomTrailing) {
                                                Text(peer.avatar)
                                                    .font(.system(size: 26))
                                                    .frame(width: 50, height: 50)
                                                    .background(Color.tgSurface2Dark)
                                                    .clipShape(Circle())
                                                if peer.isConnected {
                                                    Circle()
                                                        .fill(Color.tgOnlineGreen)
                                                        .frame(width: 13, height: 13)
                                                        .overlay(Circle().stroke(Color.tgCanvasDark, lineWidth: 2))
                                                }
                                            }
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(peer.name)
                                                    .font(.tgContactName)
                                                    .foregroundColor(.tgTextPrimaryDark)
                                                Text(peer.transport.rawValue)
                                                    .font(.tgMessagePreview)
                                                    .foregroundColor(.tgTextSecondaryDark)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundColor(.tgTextSecondaryDark)
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        Rectangle()
                                            .fill(Color.tgDividerDark)
                                            .frame(height: 0.5)
                                            .padding(.leading, 78)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

struct ChatsListView: View {
    @EnvironmentObject var mesh: MeshManager
    var onOpenRoom: (ChatRoom) -> Void
    var onCreateGroup: () -> Void

    var body: some View {
        ZStack {
            Color.tgCanvasDark.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text("Чаты")
                        .font(.tgLargeTitle)
                        .foregroundColor(.tgTextPrimaryDark)
                    Spacer()
                    Button(action: onCreateGroup) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 20))
                            .foregroundColor(.tgAccent)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.tgSurface1Dark)
                Rectangle().fill(Color.tgDividerDark).frame(height: 0.5)

                if mesh.rooms.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Text("Нет активных чатов")
                            .font(.tgContactName)
                            .foregroundColor(.tgTextPrimaryDark)
                        Text("Открой вкладку «Рядом» или создай группу")
                            .font(.tgMessagePreview)
                            .foregroundColor(.tgTextSecondaryDark)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(mesh.rooms) { room in
                                Button {
                                    onOpenRoom(room)
                                } label: {
                                    VStack(spacing: 0) {
                                        HStack(spacing: 12) {
                                            Text(room.avatar)
                                                .font(.system(size: 26))
                                                .frame(width: 54, height: 54)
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
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        Rectangle()
                                            .fill(Color.tgDividerDark)
                                            .frame(height: 0.5)
                                            .padding(.leading, 82)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

struct ChatDetailView: View {
    @EnvironmentObject var mesh: MeshManager
    let room: ChatRoom
    let isEmbedded: Bool

    @State private var inputText: String = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedTTL: TTLOption = .off

    var messages: [ChatMessage] {
        mesh.messagesByChat[room.id] ?? []
    }

    var body: some View {
        ZStack {
            Color.tgCanvasDark.ignoresSafeArea()

            VStack(spacing: 0) {
                // Telegram-style header
                HStack(spacing: 12) {
                    Text(room.avatar)
                        .font(.system(size: 20))
                        .frame(width: 36, height: 36)
                        .background(Color.tgSurface2Dark)
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(room.title)
                            .font(.tgNavTitle)
                            .foregroundColor(.tgTextPrimaryDark)
                        Text(room.id == "global" ? "все устройства рядом" : (room.isGroup ? "локальная группа" : "в сети • Bluetooth"))
                            .font(.system(size: 12))
                            .foregroundColor(.tgAccentLight)
                    }
                    Spacer()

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
                            .padding(6)
                    }

                    Button {
                        mesh.clearChat(chatId: room.id)
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(.tgDestructive)
                            .padding(6)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.tgSurface1Dark)
                Rectangle().fill(Color.tgDividerDark).frame(height: 0.5)

                // Messages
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

                        TextField("Сообщение", text: $inputText, axis: .vertical)
                            .font(.system(size: 16))
                            .foregroundColor(.tgTextPrimaryDark)
                            .lineLimit(1...5)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.tgSurface2Dark)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                        Button {
                            mesh.sendText(inputText, in: room.id, ttl: selectedTTL)
                            inputText = ""
                        } label: {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 21))
                                .foregroundColor(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .tgTextSecondaryDark : .tgAccent)
                        }
                        .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.tgSurface1Dark)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MessageBubble: View {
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
    let avatars = ["⚡️", "🦊", "🚀", "🎧", "👾", "🌊", "🔥", "🌙"]

    var body: some View {
        List {
            Section("Профиль") {
                TextField("Твоё имя", text: $mesh.myName)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(avatars, id: \.self) { emoji in
                            Button {
                                mesh.myAvatar = emoji
                            } label: {
                                Text(emoji)
                                    .font(.title2)
                                    .padding(8)
                                    .background(mesh.myAvatar == emoji ? Color.tgAccent.opacity(0.35) : Color.tgSurface2Dark)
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

            Section("Оформление") {
                Picker("Тип меню", selection: $menuStyleRaw) {
                    ForEach(MenuStyleOption.allCases) { opt in
                        Text(opt.title).tag(opt.rawValue)
                    }
                }
            }

            Section("Приватность и связь") {
                Toggle("Видимость для устройств рядом", isOn: $mesh.isDiscoverable)
                    .tint(.tgAccent)

                Picker("Самоуничтожение", selection: $mesh.defaultTTL) {
                    ForEach(TTLOption.allCases) { opt in
                        Text(opt.label).tag(opt)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.tgCanvasDark)
    }
}
