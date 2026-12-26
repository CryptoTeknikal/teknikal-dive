import SwiftUI

enum Brand {
    static let blue = Color(red: 0x29 / 255, green: 0x62 / 255, blue: 1)
    static let card = Color(red: 0.07, green: 0.08, blue: 0.1)
}

struct BarView: View {
    static let width: CGFloat = 460

    @ObservedObject var model: Model
    @State private var typed = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !model.line.isEmpty {
                Text(model.line)
                    .font(.system(size: 13))
                    .foregroundStyle(model.isProblem ? Color.orange : .white.opacity(0.92))
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            if let question = model.question { asking(question) }
            HStack(spacing: 10) {
                microphone
                TextField("", text: $typed, prompt: Text(hint).foregroundColor(.white.opacity(0.6)))
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .focused($isTyping)
                    .onSubmit(send)
                if model.isHolding { small("Continue", "play.fill") { model.carryOn() } }
                if model.isBusy { small("Stop (Esc twice)", "stop.fill") { model.stop() } }
                small("Hide", "xmark") { model.hide() }
            }
        }
        .padding(12)
        .frame(width: BarView.width)
        .background(Brand.card.opacity(0.96), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1))
        .fixedSize(horizontal: false, vertical: true)
        .background(
            GeometryReader { size in
                Color.clear
                    .onAppear { model.stage.fit(size.size.height) }
                    .onChange(of: size.size.height) { model.stage.fit(size.size.height) }
            }
        )
        .frame(maxHeight: .infinity, alignment: .bottom)
        .environment(\.colorScheme, .dark)
    }

    private var hint: String {
        if model.isHearing { return "Hearing you..." }
        return model.isListening ? "Listening, just talk" : "Tap the mic, or type"
    }

    private var microphone: some View {
        Button(action: model.toggleListening) {
            Image(systemName: model.isListening || model.isHearing ? "mic.fill" : "mic")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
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

    private func asking(_ question: String) -> some View {
        HStack(spacing: 8) {
            Text(question)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("No") { model.answer(false) }.buttonStyle(Pill(color: .white.opacity(0.16)))
            Button("Allow") { model.answer(true) }.buttonStyle(Pill(color: Brand.blue))
        }
        .padding(.horizontal, 4)
    }

    private func small(_ name: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.1), in: Circle())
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

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background(color.opacity(configuration.isPressed ? 0.6 : 1), in: Capsule())
    }
}
