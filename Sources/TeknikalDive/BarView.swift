import DiveCore
import SwiftUI

enum Brand {
    static let blue = Color(red: 0x29 / 255, green: 0x62 / 255, blue: 1)
    static let card = Color(red: 0.07, green: 0.08, blue: 0.1)
}

struct BarView: View {
    private static let width: CGFloat = 460

    @ObservedObject var model: Model
    @ObservedObject var settings: Settings
    @State private var typed = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !model.line.isEmpty {
                Text(model.line)
                    .font(.system(size: 13 * scale))
                    .foregroundStyle(model.isProblem ? Color.orange : .white.opacity(0.92))
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            if let question = model.question { asking(question) }
            ForEach(model.watches) { watching($0) }
            HStack(spacing: 10) {
                microphone
                TextField("", text: $typed, prompt: Text(hint).foregroundColor(.white.opacity(0.6)))
                    .textFieldStyle(.plain)
                    .font(.system(size: 14 * scale))
                    .foregroundStyle(.white)
                    .focused($isTyping)
                    .onSubmit(send)
                if model.isHolding { small("Continue", "play.fill") { model.carryOn() } }
                if model.isBusy || model.isSpeaking { small("Stop (Esc twice)", "stop.fill") { model.stop() } }
                askFirstSwitch
                voiceSwitch
                small("Hide", "xmark") { model.hide() }
            }
        }
        .padding(12)
        .frame(width: BarView.width * scale)
        .background(Brand.card.opacity(0.96), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1))
        .fixedSize(horizontal: false, vertical: true)
        .background(
            GeometryReader { size in
                Color.clear
                    .onAppear { model.stage.fit(size.size) }
                    .onChange(of: size.size) { model.stage.fit(size.size) }
            }
        )
        .frame(maxHeight: .infinity, alignment: .bottom)
        .environment(\.colorScheme, .dark)
    }

    private var scale: CGFloat { settings.textSize / TextSize.normal }

    private var hint: String {
        if model.isHearing { return "Hearing you..." }
        return model.isListening ? "Listening, just talk" : "Tap the mic, or type"
    }

    private var microphone: some View {
        Button(action: model.toggleListening) {
            Image(systemName: model.isListening || model.isHearing ? "mic.fill" : "mic")
                .font(.system(size: 15 * scale, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34 * scale, height: 34 * scale)
                .background(model.isListening || model.isHearing ? Brand.blue : .white.opacity(0.12), in: Circle())
                .overlay(
                    Circle().stroke(Brand.blue.opacity(0.7), lineWidth: 3)
                        .scaleEffect(1 + model.level * 0.35)
                        .opacity(model.isHearing ? 1 : 0))
                .animation(.easeOut(duration: 0.1), value: model.level)
        }
        .buttonStyle(.plain)
        .help(model.isListening ? "Stop listening" : "Listen until tapped again")
        .accessibilityLabel(model.isListening ? "Stop listening" : "Start listening")
    }

    private var askFirstSwitch: some View {
        small(
            settings.asksFirst ? "Stop asking before it sends, deletes or pays" : "Ask before it sends, deletes or pays",
            settings.asksFirst ? "hand.raised.fill" : "hand.raised.slash.fill", isOn: settings.asksFirst
        ) { settings.asksFirst.toggle() }
    }

    private var voiceSwitch: some View {
        small(
            settings.readsAloud ? "Stop reading replies aloud" : "Read replies aloud",
            settings.readsAloud ? "speaker.wave.2.fill" : "speaker.slash.fill", isOn: settings.readsAloud
        ) { model.toggleReadingAloud() }
    }

    private func asking(_ question: String) -> some View {
        HStack(spacing: 8) {
            Text(question)
                .font(.system(size: 13 * scale, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("No") { model.answer(false) }.buttonStyle(Pill(color: .white.opacity(0.16), scale: scale))
            Button("Allow") { model.answer(true) }.buttonStyle(Pill(color: Brand.blue, scale: scale))
        }
        .padding(.horizontal, 4)
    }

    private func watching(_ watch: Watch) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "eye.fill")
                .font(.system(size: 11 * scale, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
            Text("Waiting for \(watch.topic.title)")
                .font(.system(size: 12 * scale))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .help("Then: \(watch.then)")
            Spacer(minLength: 8)
            small("Stop waiting for \(watch.topic.title)", "xmark") { model.forget(watch) }
        }
        .padding(.leading, 4)
    }

    private func small(
        _ name: String, _ icon: String, isOn: Bool = false, _ action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11 * scale, weight: .bold))
                .foregroundStyle(.white.opacity(isOn ? 1 : 0.8))
                .frame(width: 26 * scale, height: 26 * scale)
                .background(isOn ? Brand.blue : .white.opacity(0.1), in: Circle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
    }

    private func send() {
        let words = typed
        typed = ""
        isTyping = false
        model.say(words)
    }
}

private struct Pill: ButtonStyle {
    let color: Color
    let scale: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13 * scale, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14 * scale)
            .frame(height: 28 * scale)
            .background(color.opacity(configuration.isPressed ? 0.6 : 1), in: Capsule())
    }
}
