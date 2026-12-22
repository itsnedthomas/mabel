import SwiftUI

/// The question field pinned above the keyboard, with the page fading out beneath it.
struct QuestionBar: View {
    @Binding var question: String
    var isFocused: FocusState<Bool>.Binding
    let isBusy: Bool
    let onSend: () -> Void

    private var canSend: Bool { !isBusy && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(alignment: .bottom, spacing: Theme.Gap.xs) {
            TextField("Ask about this book", text: $question, prompt: Text("Ask about this book").foregroundStyle(Theme.Colour.muted), axis: .vertical)
                .font(Theme.Text.large)
                .foregroundStyle(Theme.Colour.ink)
                .lineLimit(1...4)
                .submitLabel(.send)
                .focused(isFocused)
                .padding(.vertical, 14)
                .onChange(of: question) { _, text in
                    // A field that grows takes Return as a new line, so Return is caught here and sends.
                    guard text.hasSuffix("\n") else { return }
                    question = String(text.dropLast())
                    if canSend { onSend() }
                }
            send
        }
        .padding(.leading, Theme.Gap.edge)
        .padding(.trailing, Theme.Gap.xs)
        .frame(minHeight: Theme.Size.bar)
        .background {
            let shape = RoundedRectangle(cornerRadius: Theme.Size.bar / 2, style: .continuous)
            shape.fill(.white)
                .overlay { shape.stroke(Theme.Colour.ink.opacity(0.09), lineWidth: 1) }
                .shadow(color: Theme.Colour.ink.opacity(0.04), radius: 2, y: 2)
                .shadow(color: Theme.Colour.ink.opacity(0.12), radius: 14, y: 10)
        }
        .contentShape(.rect)
        .onTapGesture { isFocused.wrappedValue = true }
        .padding(.horizontal, Theme.Gap.edge)
        .padding(.bottom, isFocused.wrappedValue ? Theme.Gap.s : Theme.Gap.xs)
        .background { fade }
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    private var send: some View {
        Button(action: onSend) {
            Image(systemName: "arrow.up")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(canSend ? Theme.Colour.buttonText : Theme.Colour.sendIcon)
                .frame(width: 36, height: 36)
                .background {
                    Circle().fill(Theme.Colour.sendGround)
                    Circle().fill(Theme.Colour.button).overlay { Circle().strokeBorder(Theme.Colour.buttonEdge) }.opacity(canSend ? 1 : 0)
                }
                .frame(width: Theme.Size.tap, height: Theme.Size.tap)
                .contentShape(.rect)
        }
        .buttonStyle(.pressed)
        .disabled(!canSend)
        .animation(.easeOut(duration: 0.15), value: canSend)
        .padding(.bottom, 4)
        .accessibilityLabel("Send")
    }

    private var fade: some View {
        LinearGradient(stops: [
            .init(color: .white.opacity(0), location: 0),
            .init(color: .white.opacity(0.94), location: 0.35),
            .init(color: .white, location: 0.54)
        ], startPoint: .top, endPoint: .bottom)
        .padding(.top, -60)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
