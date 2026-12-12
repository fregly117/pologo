import Foundation
import CallKit
import Combine

/// Telefon görüşmesinin durumunu izler. PoloGo'dan başlatılan arama sürerken uygulamanın içinde
/// "görüşme" kartı gösterilir (kişi adı, süre). Görüşme bitince kart kapanır.
/// Not: iOS, hücresel aramayı başka bir uygulamanın içinde yürütmeye izin vermez; aramanın kendisini
/// telefonun arama ekranı başlatır. Görüşme sürerken PoloGo'ya dönülebilir ve her şey çalışmaya devam eder.
final class CallMonitor: NSObject, ObservableObject, CXCallObserverDelegate {
    enum Phase: Equatable { case idle, dialing, active, ended }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var name: String?
    @Published private(set) var number: String?
    @Published private(set) var connectedAt: Date?
    @Published private(set) var incoming = false

    private let observer = CXCallObserver()
    private var pendingSince: Date?
    private var clearWork: DispatchWorkItem?

    override init() {
        super.init()
        observer.setDelegate(self, queue: .main)
    }

    /// PoloGo bir arama başlattığında
    func willCall(name: String?, number: String) {
        clearWork?.cancel()
        self.name = name
        self.number = number
        connectedAt = nil
        incoming = false
        pendingSince = Date()
        phase = .dialing
        // arama ekranı onaylanmazsa (Vazgeç) kart 20 sn sonra kapanır
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.phase == .dialing, self.observer.calls.isEmpty else { return }
            self.reset()
        }
        clearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: work)
    }

    func dismiss() { reset() }

    var isVisible: Bool { phase != .idle }

    func callObserver(_ callObserver: CXCallObserver, callChanged call: CXCall) {
        if call.hasEnded {
            guard phase != .idle else { return }
            phase = .ended
            clearWork?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.reset() }
            clearWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
        } else if call.hasConnected {
            incoming = !call.isOutgoing && name == nil
            if phase == .idle && call.isOutgoing == false {
                name = nil
                number = nil
            }
            if connectedAt == nil { connectedAt = Date() }
            phase = .active
        } else if call.isOutgoing {
            phase = .dialing
        } else if phase == .idle {
            // gelen arama çalıyor
            incoming = true
            name = nil
            number = nil
            phase = .dialing
        }
    }

    private func reset() {
        phase = .idle
        name = nil
        number = nil
        connectedAt = nil
        incoming = false
        pendingSince = nil
    }
}
