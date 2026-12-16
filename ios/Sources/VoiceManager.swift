import Foundation
import AVFoundation
import UserNotifications

final class VoiceAndNotifyManager: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var isRecording = false
    @Published var recordingSeconds: Int = 0
    @Published var playingMessageId: String?

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var currentRecordingURL: URL?
    private var recTimer: Timer?

    override init() {
        super.init()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func sendLocalNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func toggleRecording(onFinished: @escaping (Data) -> Void) {
        if isRecording {
            stopRecording(onFinished: onFinished)
        } else {
            startRecording()
        }
    }

    func startRecording() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("voice_\(UUID().uuidString).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 16000,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
            recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder?.record()
            currentRecordingURL = url
            DispatchQueue.main.async {
                self.isRecording = true
                self.recordingSeconds = 0
                self.recTimer?.invalidate()
                self.recTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                    DispatchQueue.main.async {
                        guard let self = self else { return }
                        self.recordingSeconds += 1
                        if self.recordingSeconds >= 1800 { // Max 30 minutes
                            self.recTimer?.invalidate()
                            self.recTimer = nil
                            self.recorder?.stop()
                            self.isRecording = false
                        }
                    }
                }
            }
        } catch {
            isRecording = false
        }
    }

    func cancelRecording() {
        recTimer?.invalidate()
        recTimer = nil
        recorder?.stop()
        isRecording = false
        recordingSeconds = 0
        if let url = currentRecordingURL {
            try? FileManager.default.removeItem(at: url)
        }
        currentRecordingURL = nil
    }

    func stopRecording(onFinished: @escaping (Data) -> Void) {
        recTimer?.invalidate()
        recTimer = nil
        recorder?.stop()
        isRecording = false
        recordingSeconds = 0
        if let url = currentRecordingURL, let data = try? Data(contentsOf: url) {
            onFinished(data)
            try? FileManager.default.removeItem(at: url)
        }
    }

    func playAudio(_ data: Data, messageId: String) {
        if playingMessageId == messageId {
            player?.stop()
            playingMessageId = nil
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            player = try AVAudioPlayer(data: data)
            player?.delegate = self
            player?.play()
            playingMessageId = messageId
        } catch {
            playingMessageId = nil
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            self.playingMessageId = nil
        }
    }
}
