import Foundation
import Network
import Combine

@MainActor
final class NetworkMonitor: ObservableObject {
    @Published private(set) var isWiFiStatusKnown = false
    @Published private(set) var isWiFiConnected = false

    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "TeraPlayer.NetworkMonitor")
    private var isStarted = false

    // オンラインモードを選択した場合だけ監視を開始する。
    func start() {
        guard !isStarted else { return }
        isStarted = true
        isWiFiStatusKnown = false
        isWiFiConnected = false

        let newMonitor = NWPathMonitor()
        monitor = newMonitor
        newMonitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied && path.usesInterfaceType(.wifi)
            Task { @MainActor [weak self] in
                guard let self, self.isStarted else { return }
                self.isWiFiConnected = connected
                self.isWiFiStatusKnown = true
            }
        }
        newMonitor.start(queue: queue)
    }

    // オフラインモードではNWPathMonitor自体を停止する。
    func stop() {
        guard isStarted else { return }
        isStarted = false
        monitor?.pathUpdateHandler = nil
        monitor?.cancel()
        monitor = nil
        isWiFiStatusKnown = false
        isWiFiConnected = false
    }
}