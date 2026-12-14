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
        case .settings: return "slider.horizontal.3"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var mesh: MeshManager
    @StateObject var nfc = NFCManager()
    @State private var selectedTab: AppTab = .radar
    @State private var activeRoom: ChatRoom?
    @State private var showCreateGroup = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                PulseBackground()

                Group {
                    switch selectedTab {
                    case .radar:
                        RadarView(nfc: nfc, onOpenRoom: { activeRoom = $0 }, onCreateGroup: { showCreateGroup = true })
                    case .chats:
                        ChatsListView(onOpenRoom: { activeRoom = $0 }, onCreateGroup: { showCreateGroup = true })
                    case .global:
                        ChatDetailView(
                            room: ChatRoom(
                                id: "global",
                                title: "Общий эфир",
                                avatar: "📡",
                                isGroup: true,
                                memberIds: [],
                                lastMessageText: "",
                                lastMessageDate: Date(),
                                supportsPhotos: true
                            ),
                            isEmbedded: true
                        )
                    case .settings:
                        SettingsView()
                    }
                }
                .padding(.bottom, 76)

                // Floating Liquid Glass Tab Bar
                HStack(spacing: 4) {
                    ForEach(AppTab.allCases, id: \.self) { tab in
                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                selectedTab = tab
                            }
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 18, weight: .semibold))
                                Text(tab.title)
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .foregroundColor(selectedTab == tab ? .white : .white.opacity(0.55))
                            .background(
                                Group {
                                    if selectedTab == tab {
                                        Capsule()
                                            .fill(Color.white.opacity(0.16))
                                    }
                                }
                            )
                        }
                    }
                }
                .padding(6)
                .liquidGlassCapsule()
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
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
}

struct RadarView: View {
    @EnvironmentObject var mesh: MeshManager
    @ObservedObject var nfc: NFCManager
    var onOpenRoom: (ChatRoom) -> Void
    var onCreateGroup: () -> Void

    @State private var pulseScale: CGFloat = 0.85

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Pulse")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(.white)
                        Text("Устройства рядом (Multipeer + BLE)")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.65))
                    }
                    Spacer()
                    Button(action: onCreateGroup) {
                        Image(systemName: "person.2.badge.plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(12)
                            .liquidGlassCapsule()
                    }
                }
                .padding(.horizontal)
                .padding(.top, 12)

                // Radar animation card
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .stroke(Color.blue.opacity(0.28), lineWidth: 2)
                            .frame(width: 110, height: 110)
                            .scaleEffect(pulseScale)
                            .opacity(Double(1.8 - pulseScale))
                        Circle()
                            .fill(Color.blue.opacity(0.2))
                            .frame(width: 64, height: 64)
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .onAppear {
                        withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: false)) {
                            pulseScale = 1.6
                        }
                    }

                    Text(mesh.nearbyPeers.isEmpty ? "Ищем устройства поблизости..." : "Найдено рядом: \(mesh.nearbyPeers.count)")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(.white.opacity(0.85))

                    Button {
                        nfc.startScan()
                    } label: {
                        Label("Добавить по NFC", systemImage: "wave.3.right.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(
                                LinearGradient(
                                    colors: [Color(red: 0.30, green: 0.52, blue: 1.0), Color(red: 0.58, green: 0.34, blue: 0.96)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .clipShape(Capsule())
                    }

                    if !nfc.lastStatus.isEmpty {
                        Text(nfc.lastStatus)
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .liquidGlassCard(cornerRadius: 28)
                .padding(.horizontal)

                // Nearby peers list
                VStack(spacing: 12) {
                    ForEach(mesh.nearbyPeers) { peer in
                        Button {
                            let room = mesh.openDirectChat(with: peer)
                            onOpenRoom(room)
                        } label: {
                            HStack(spacing: 14) {
                                Text(peer.avatar)
                                    .font(.system(size: 28))
                                    .frame(width: 48, height: 48)
                                    .background(Color.white.opacity(0.1))
                                    .clipShape(Circle())

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(peer.name)
                                        .font(.headline)
                                        .foregroundColor(.white)
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(peer.isConnected ? Color.green : Color.orange)
                                            .frame(width: 7, height: 7)
                                        Text(peer.transport.rawValue)
                                            .font(.caption)
                                            .foregroundColor(peer.transport.badgeColor)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.white.opacity(0.4))
                            }
                            .padding(14)
                            .liquidGlassCard(cornerRadius: 20)
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

struct ChatsListView: View {
    @EnvironmentObject var mesh: MeshManager
    var onOpenRoom: (ChatRoom) -> Void
    var onCreateGroup: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Text("Чаты")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    Button(action: onCreateGroup) {
                        Label("Группа", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .liquidGlassCapsule()
                    }
                }
                .padding(.horizontal)
                .padding(.top, 12)

                if mesh.rooms.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 40))
                            .foregroundColor(.white.opacity(0.4))
                        Text("Пока нет активных чатов")
                            .foregroundColor(.white.opacity(0.65))
                        Text("Выбери устройство на вкладке «Рядом» или создай группу")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.45))
                            .multilineTextAlignment(.center)
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity)
                    .liquidGlassCard()
                    .padding(.horizontal)
                } else {
                    ForEach(mesh.rooms) { room in
                        Button {
                            onOpenRoom(room)
                        } label: {
                            HStack(spacing: 14) {
                                Text(room.avatar)
                                    .font(.system(size: 26))
                                    .frame(width: 48, height: 48)
                                    .background(Color.white.opacity(0.1))
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(room.title)
                                        .font(.headline)
                                        .foregroundColor(.white)
                                    Text(room.lastMessageText)
                                        .font(.subheadline)
                                        .foregroundColor(.white.opacity(0.6))
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.white.opacity(0.35))
                            }
                            .padding(14)
                            .liquidGlassCard(cornerRadius: 20)
                        }
                        .padding(.horizontal)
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
            if !isEmbedded {
                PulseBackground()
            }

            VStack(spacing: 0) {
                // Header
                HStack(spacing: 12) {
                    Text(room.avatar)
                        .font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(room.title)
                            .font(.headline)
                            .foregroundColor(.white)
                        Text(room.id == "global" ? "Все устройства рядом" : (room.isGroup ? "Локальная группа" : "Bluetooth-чат"))
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.6))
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
                            .foregroundColor(selectedTTL == .off ? .white.opacity(0.8) : .orange)
                            .padding(8)
                    }

                    Button {
                        mesh.clearChat(chatId: room.id)
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(.red.opacity(0.85))
                            .padding(8)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .liquidGlassCard(cornerRadius: 22)
                .padding(.horizontal, 12)
                .padding(.top, 8)

                // Messages
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(messages) { msg in
                                MessageBubble(msg: msg)
                                    .id(msg.id)
                            }
                        }
                        .padding(14)
                    }
                    .onChange(of: messages.count) { _ in
                        if let last = messages.last {
                            withAnimation {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }

                // Input Bar
                HStack(spacing: 10) {
                    if room.supportsPhotos {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Image(systemName: "photo.fill")
                                .font(.system(size: 18))
                                .foregroundColor(.white.opacity(0.85))
                                .padding(10)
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

                    TextField("Сообщение...", text: $inputText)
                        .foregroundColor(.white)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 6)

                    Button {
                        mesh.sendText(inputText, in: room.id, ttl: selectedTTL)
                        inputText = ""
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 30))
                            .foregroundColor(inputText.isEmpty ? .white.opacity(0.3) : Color(red: 0.35, green: 0.62, blue: 1.0))
                    }
                    .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .liquidGlassCapsule()
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MessageBubble: View {
    let msg: ChatMessage

    var body: some View {
        HStack {
            if msg.isFromMe { Spacer(minLength: 48) }

            VStack(alignment: msg.isFromMe ? .trailing : .leading, spacing: 5) {
                if !msg.isFromMe {
                    Text(msg.senderName)
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white.opacity(0.65))
                }

                if let data = msg.imageData, let uiImg = UIImage(data: data) {
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: 210, maxHeight: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    Text(msg.text)
                        .font(.body)
                        .foregroundColor(.white)
                }

                HStack(spacing: 4) {
                    if msg.ttlSeconds > 0 {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 9))
                            .foregroundColor(.orange)
                    }
                    Text(msg.timestamp, style: .time)
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.6))
                    if msg.isFromMe {
                        Text(msg.status == .delivered ? "✓✓" : "✓")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(msg.status == .delivered ? Color(red: 0.45, green: 0.88, blue: 1.0) : .white.opacity(0.55))
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                Group {
                    if msg.isFromMe {
                        LinearGradient(
                            colors: [Color(red: 0.24, green: 0.46, blue: 0.96).opacity(0.85), Color(red: 0.48, green: 0.28, blue: 0.88).opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    } else {
                        Color.white.opacity(0.11)
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
            )

            if !msg.isFromMe { Spacer(minLength: 48) }
        }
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
            ZStack {
                PulseBackground()
                VStack(spacing: 16) {
                    TextField("Название группы", text: $groupName)
                        .padding(14)
                        .liquidGlassCard(cornerRadius: 16)
                        .padding(.horizontal)

                    List {
                        ForEach(mesh.nearbyPeers) { peer in
                            Button {
                                if selectedIds.contains(peer.id) {
                                    selectedIds.remove(peer.id)
                                } else {
                                    selectedIds.insert(peer.id)
                                }
                            } label: {
                                HStack {
                                    Text(peer.avatar)
                                    Text(peer.name).foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: selectedIds.contains(peer.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(selectedIds.contains(peer.id) ? .blue : .gray)
                                }
                            }
                            .listRowBackground(Color.white.opacity(0.06))
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
                .padding(.top)
            }
            .navigationTitle("Новая группа")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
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
    let avatars = ["⚡️", "🦊", "🚀", "🎧", "👾", "🌊", "🔥", "🌙"]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Text("Настройки")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.top, 12)

                VStack(alignment: .leading, spacing: 14) {
                    Text("Профиль")
                        .font(.headline)
                        .foregroundColor(.white.opacity(0.8))

                    TextField("Твоё имя", text: $mesh.myName)
                        .padding(12)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .foregroundColor(.white)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(avatars, id: \.self) { emoji in
                                Button {
                                    mesh.myAvatar = emoji
                                } label: {
                                    Text(emoji)
                                        .font(.title2)
                                        .padding(10)
                                        .background(mesh.myAvatar == emoji ? Color.blue.opacity(0.35) : Color.white.opacity(0.07))
                                        .clipShape(Circle())
                                }
                            }
                        }
                    }

                    Text("Твой ID: \(mesh.myId)")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.5))
                }
                .padding(18)
                .liquidGlassCard()
                .padding(.horizontal)

                VStack(alignment: .leading, spacing: 14) {
                    Toggle("Видимость для устройств рядом", isOn: $mesh.isDiscoverable)
                        .tint(.blue)

                    HStack {
                        Text("Самоуничтожение по умолчанию")
                            .foregroundColor(.white)
                        Spacer()
                        Picker("", selection: $mesh.defaultTTL) {
                            ForEach(TTLOption.allCases) { opt in
                                Text(opt.label).tag(opt)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }
                .padding(18)
                .liquidGlassCard()
                .padding(.horizontal)
            }
        }
    }
}
