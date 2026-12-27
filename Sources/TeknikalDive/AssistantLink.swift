import CoreGraphics
import DiveCore
import Foundation

@MainActor
final class AssistantLink {
    private static let patience: TimeInterval = 120

    private let brain: BrainLink
    private let settings: Settings
    private unowned let model: Model
    private var watch = AskWatch()
    private var starting: (id: String, task: Task<Void, Never>)?
    private var sending: Task<Void, Never>?
    private var awake: NSObjectProtocol?

    init(brain: BrainLink, settings: Settings, model: Model) {
        self.brain = brain
        self.settings = settings
        self.model = model
        Task { [weak self] in
            var wait = 2.0
            while let isReached = await self?.listen() {
                wait = isReached ? 2 : min(wait * 2, 60)
                if !isReached { try? await Task.sleep(for: .seconds(wait)) }
            }
        }
    }

    func saw(_ event: DiveEvent) {
        guard let ask = watch.ask, let report = watch.saw(event) else { return }
        send(report, on: ask.id)
    }

    func ended(_ turn: Turn) {
        guard let ask = turn.ask else { return }
        watch.end(ask)
        send(Report(turn), on: ask)
    }

    private var isOn: Bool { settings.takesAsks && brain.status == .known }

    private func listen() async -> Bool {
        stayAwake(isOn)
        guard isOn else {
            try? await Task.sleep(for: .seconds(2))
            return true
        }
        guard let orders = await brain.orders() else { return false }
        if isOn { orders.forEach(follow) }
        return true
    }

    private func follow(_ order: Order) {
        if let ask = Ask(order) { return start(ask) }
        if order.kind == .stop, let starting, starting.id == order.id { return starting.task.cancel() }
        guard watch.fits(order) else { return }
        if order.kind == .stop { model.stop() } else { model.answer(order.yes == true) }
    }

    private func start(_ ask: Ask) {
        guard starting == nil, watch.ask == nil else {
            return send(Report(.refused, "Teknikal Dive is busy with another ask."), on: ask.id)
        }
        send(Report(.working), on: ask.id)
        starting = (
            ask.id,
            Task {
                let problem = await begin(ask)
                starting = nil
                if let problem {
                    watch.end(ask.id)
                    send(Report(.refused, problem), on: ask.id)
                } else if Task.isCancelled, watch.ask == nil {
                    send(Report(.stopped, "Stopped before it started."), on: ask.id)
                } else if Task.isCancelled {
                    model.stop()
                }
            }
        )
    }

    private func begin(_ ask: Ask) async -> String? {
        guard !isLocked else { return "The Mac is locked." }
        if model.isInUse { send(Report(.holding), on: ask.id) }
        let until = Date().addingTimeInterval(AssistantLink.patience)
        while model.isInUse, !Task.isCancelled {
            guard Date() < until else { return "The user is using the Mac right now." }
            try? await Task.sleep(for: .seconds(1))
        }
        guard !Task.isCancelled else { return nil }
        watch.begin(ask)
        return await model.take(ask)
    }

    private func send(_ report: Report, on ask: String) {
        let earlier = sending
        sending = Task { [brain] in
            await earlier?.value
            for seconds in [2.0, 5, 15, 30, 60] {
                guard await brain.report(report, on: ask) == .later, report.isLast || report.state == .asking else { return }
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
    }

    private var isLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    private func stayAwake(_ wanted: Bool) {
        guard wanted == (awake == nil) else { return }
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = wanted
            ? ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Waiting for your assistant") : nil
    }
}
