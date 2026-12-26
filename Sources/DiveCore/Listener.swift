import Foundation

public enum ListenerEvent: Equatable, Sendable {
    case hearing
    case ended
    case nothing
    case words(String)
    case problem(String)
}

public actor Listener {
    private let makeEar: @Sendable () -> Ear
    private let onEvent: @Sendable (ListenerEvent) async -> Void
    private var detector = UtteranceDetector()
    private var ear: Ear?
    private var isOpen = false
    private var isHeld = false
    private var lastDelivery: Task<Void, Never>?

    public init(
        makeEar: @escaping @Sendable () -> Ear, onEvent: @escaping @Sendable (ListenerEvent) async -> Void
    ) {
        self.makeEar = makeEar
        self.onEvent = onEvent
    }

    public func hear(_ frame: [Int16]) async {
        if isHeld {
            await ear?.hear(frame)
            return
        }
        guard isOpen else { return }
        for event in detector.add(frame) {
            switch event {
            case .began(let samples):
                ear = makeEar()
                await onEvent(.hearing)
                await ear?.hear(samples)
            case .more(let samples): await ear?.hear(samples)
            case .ended: await deliver()
            case .dropped: await drop()
            }
        }
    }

    public func open(_ wanted: Bool) async {
        isOpen = wanted
        detector = UtteranceDetector()
        if !isHeld { await drop() }
    }

    public func press() async {
        await drop()
        isHeld = true
        ear = makeEar()
        await onEvent(.hearing)
    }

    public func release(send: Bool) async {
        guard isHeld else { return }
        isHeld = false
        detector = UtteranceDetector()
        if send { await deliver() } else { await drop() }
    }

    public func settled() async { await lastDelivery?.value }

    private func deliver() async {
        guard let finished = ear else { return }
        ear = nil
        await onEvent(.ended)
        let earlier = lastDelivery
        lastDelivery = Task { [onEvent] in
            let heard: ListenerEvent
            do {
                let words = try await finished.finish()
                heard = words.contains(where: \.isLetter) || words.contains(where: \.isNumber) ? .words(words) : .nothing
            } catch { heard = .problem(error.localizedDescription) }
            await earlier?.value
            await onEvent(heard)
        }
    }

    private func drop() async {
        guard let dropped = ear else { return }
        ear = nil
        await dropped.cancel()
        await onEvent(.nothing)
    }
}
