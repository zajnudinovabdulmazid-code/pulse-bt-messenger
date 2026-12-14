import Foundation
import CoreNFC

final class NFCManager: NSObject, ObservableObject, NFCNDEFReaderSessionDelegate {
    @Published var lastStatus: String = ""
    var onPeerScanned: ((String, String, String) -> Void)?

    private var session: NFCNDEFReaderSession?

    func startScan() {
        guard NFCNDEFReaderSession.readingAvailable else {
            lastStatus = "NFC недоступен на этом устройстве"
            return
        }
        session = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: true)
        session?.alertMessage = "Поднеси телефон к устройству или NFC-метке Pulse"
        session?.begin()
    }

    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        DispatchQueue.main.async {
            if let nfcError = error as? NFCReaderError, nfcError.code != .readerSessionInvalidationErrorUserCanceled {
                self.lastStatus = "NFC: \(error.localizedDescription)"
            }
        }
    }

    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        for message in messages {
            for record in message.records {
                if let url = record.wellKnownTypeURIPayload() {
                    parsePulseURL(url)
                    return
                }
                if let text = String(data: record.payload, encoding: .utf8),
                   let range = text.range(of: "pulsebt://"),
                   let url = URL(string: String(text[range.lowerBound...])) {
                    parsePulseURL(url)
                    return
                }
            }
        }
    }

    private func parsePulseURL(_ url: URL) {
        guard url.scheme == "pulsebt",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = comps.queryItems else { return }

        let id = items.first(where: { $0.name == "id" })?.value ?? UUID().uuidString
        let name = items.first(where: { $0.name == "name" })?.value ?? "NFC Собеседник"
        let avatar = items.first(where: { $0.name == "avatar" })?.value ?? "⚡️"

        DispatchQueue.main.async {
            self.lastStatus = "Добавлен по NFC: \(name)"
            self.onPeerScanned?(id, name, avatar)
        }
    }
}
