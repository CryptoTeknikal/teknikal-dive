import DiveCore
import SwiftUI

struct SetupView: View {
    static let size = NSSize(width: 480, height: 800)

    @ObservedObject var model: Model
    @ObservedObject var settings: Settings
    @ObservedObject var brain: BrainLink
    let isHotkeyFree: (KeyCombo) -> Bool

    @State private var key = ""
    @State private var voiceKey = ""
    @State private var voices: [Voice] = []
    @State private var voiceProblem = ""
    @State private var given: [Permission: Bool] = [:]
    @State private var isRecording = false
    @State private var isTaken = false
    @State private var hotkeys = 0
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section("Claude") {
                row(isDone: model.claude == .ready, title: "Claude Code", detail: claude) {
                    if model.claude == .missing {
                        Link("Install", destination: URL(string: "https://code.claude.com/docs/en/setup")!)
                    }
                    if model.claude != .checking { Button("Check again") { Task { await model.check() } } }
                }
                Picker("Model", selection: $settings.model) {
                    ForEach(Settings.models, id: \.0) { Text($0.1).tag($0.0) }
                }
            }
            Section("Permissions") {
                ForEach(Permission.allCases, id: \.self) { permission in
                    row(isDone: given[permission] == true, title: permission.name, detail: permission.place) {
                        if given[permission] != true { Button("Allow") { permission.ask() } }
                    }
                }
            }
            Section("What it knows") {
                row(isDone: hotkeys > 0, title: "Your hotkeys", detail: knownHotkeys) {}
                TextField("Brain", text: $settings.brain, prompt: Text("Its address, if you have one"))
                    .onSubmit { Task { await brain.refresh() } }
                if BrainSite(settings.brain) != nil {
                    row(isDone: brain.status == .known, title: "Your brain", detail: knownBrain) {
                        if brain.status == .known || brain.status == .nothingYet {
                            Button("Sign out") {
                                brain.disconnect()
                                model.newSession()
                            }
                        } else if brain.status != .checking {
                            Button("Sign in with Google") {
                                Task {
                                    await brain.connect()
                                    model.newSession()
                                }
                            }
                        }
                    }
                    if brain.status == .known {
                        Toggle("Learn from what you ask it", isOn: $settings.learns)
                        Toggle(isOn: $settings.takesAsks) {
                            Text("Let your assistant ask it")
                            Text("From your brain's site, also when you are away. It always asks before it sends, deletes or pays.")
                        }
                    }
                }
            }
            Section("Speech") {
                Picker("Service", selection: $settings.provider) {
                    ForEach(SpeechProvider.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                HStack {
                    SecureField("Key", text: $key, prompt: Text("Paste your key"))
                        .onChange(of: key) { settings.set(key, for: settings.provider) }
                    Link("Get one", destination: settings.provider.keyPage)
                }
                Picker("Language", selection: $settings.language) {
                    ForEach(Settings.languages, id: \.0) { Text($0.1).tag($0.0) }
                }
                TextField("Names to expect", text: $settings.words, prompt: Text("With commas between"))
            }
            Section {
                Toggle("Read replies and questions aloud", isOn: $settings.readsAloud)
                if settings.readsAloud {
                    if settings.provider != .elevenlabs {
                        HStack {
                            SecureField("ElevenLabs key", text: $voiceKey, prompt: Text("Paste your key"))
                                .onChange(of: voiceKey) { settings.set(voiceKey, for: .elevenlabs) }
                            Link("Get one", destination: SpeechProvider.elevenlabs.keyPage)
                        }
                    }
                    HStack {
                        Picker("Voice", selection: $settings.voice) {
                            ForEach(offered) { Text($0.name).tag($0) }
                        }
                        Button("Try") { model.readAloud("Oke, sudah beres. All done.") }
                    }
                }
            } footer: {
                Text(voiceProblem.isEmpty ? "With ElevenLabs. While it talks it does not listen: tap the hotkey to cut in." : voiceProblem)
                    .foregroundStyle(voiceProblem.isEmpty ? Color.secondary : .orange)
            }
            .task(id: settings.readsAloud ? settings.key(.elevenlabs) : "") { await findVoices() }
            Section {
                Toggle("Ask before it sends, deletes or pays", isOn: $settings.asksFirst)
            } footer: {
                Text(settings.asksFirst ? "It waits for Allow or No." : "Off: it does everything at once. Move the mouse to hold it, Esc twice to stop it.")
                    .foregroundStyle(settings.asksFirst ? Color.secondary : .orange)
            }
            Section {
                LabeledContent("Hotkey") {
                    Button(isRecording ? "Press the keys..." : settings.hotkey.symbols) { isRecording.toggle() }
                        .background(KeyCatcher(isOn: $isRecording, onKeys: use))
                }
            } footer: {
                Text(isTaken ? "Another app uses that one: pick other keys." : "Tap: listen until you tap again. Hold: listen while held.")
                    .foregroundStyle(isTaken ? .orange : .secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: SetupView.size.width, height: SetupView.size.height)
        .onAppear(perform: refresh)
        .onReceive(clock) { _ in refresh() }
        .onChange(of: settings.provider, initial: true) {
            key = settings.key(settings.provider)
            voiceKey = settings.key(.elevenlabs)
        }
        .task { hotkeys = HotkeyFile.read().all.count }
    }

    private var offered: [Voice] {
        voices.contains(settings.voice) ? voices : [settings.voice] + voices
    }

    private func findVoices() async {
        voiceProblem = ""
        let key = settings.key(.elevenlabs)
        guard settings.readsAloud, !key.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        do {
            voices = try await Voice.all(key: key)
            if let same = voices.first(where: { $0.id == settings.voice.id }) { settings.voice = same }
        } catch {
            if !Task.isCancelled { voiceProblem = "No list of voices: \(error.localizedDescription)" }
        }
    }

    private var claude: String {
        switch model.claude {
        case .checking: return "Checking..."
        case .missing: return "Not found on this Mac"
        case .signedOut: return "Not signed in: run claude in Terminal once"
        case .ready: return "Signed in, uses your own plan"
        }
    }

    private var knownBrain: String {
        switch brain.status {
        case .off, .signedOut: return "Not signed in"
        case .checking: return "Checking..."
        case .known: return "Connected: it knows you and looks up the rest"
        case .nothingYet: return "Signed in, but there is nothing in it yet"
        case .unreachable: return "Could not reach it"
        case .failed(let problem): return problem
        }
    }

    private var knownHotkeys: String {
        hotkeys > 0 ? "\(hotkeys) from Karabiner-Elements, and it can press them" : "None found in Karabiner-Elements"
    }

    private func row(
        isDone: Bool, title: String, detail: String, @ViewBuilder action: () -> some View
    ) -> some View {
        HStack {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isDone ? Color.green : .secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            action()
        }
    }

    private func refresh() {
        for permission in Permission.allCases where given[permission] != permission.isGiven {
            given[permission] = permission.isGiven
        }
    }

    private func use(_ combo: KeyCombo) {
        isRecording = false
        isTaken = !isHotkeyFree(combo)
        if !isTaken { settings.hotkey = combo }
    }
}

private struct KeyCatcher: NSViewRepresentable {
    @Binding var isOn: Bool
    let onKeys: (KeyCombo) -> Void

    func makeCoordinator() -> Catcher { Catcher() }
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.onKeys = onKeys
        context.coordinator.listen(isOn)
    }

    static func dismantleNSView(_ view: NSView, coordinator: Catcher) { coordinator.listen(false) }

    @MainActor
    final class Catcher {
        var onKeys: ((KeyCombo) -> Void)?
        private var monitor: Any?

        func listen(_ wanted: Bool) {
            guard wanted == (monitor == nil) else { return }
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard wanted else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                MainActor.assumeIsolated { self?.caught(event) }
                return nil
            }
        }

        private func caught(_ event: NSEvent) {
            var modifiers = Set<KeyCombo.Modifier>()
            if event.modifierFlags.contains(.command) { modifiers.insert(.command) }
            if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
            if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
            if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
            guard let combo = KeyCombo(code: event.keyCode, modifiers: modifiers) else { return }
            let isFunctionKey = combo.key.name.hasPrefix("f") && combo.key.name.count > 1
            if isFunctionKey || !modifiers.subtracting([.shift]).isEmpty { onKeys?(combo) }
        }
    }
}
