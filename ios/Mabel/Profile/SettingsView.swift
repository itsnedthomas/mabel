import SwiftUI

/// What's kept on the phone, what's sent to Claude, and the way to delete it all.
struct SettingsView: View {
    let library: Library
    let onBack: () -> Void

    @State private var deleting: Deleting?
    @State private var couldNotDelete = false

    private enum Deleting { case first, second }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                group("On This Phone", [
                    ("book.closed", "Your books and their covers"),
                    ("text.bubble", "Your questions and answers"),
                    ("person", "Your name and photo")
                ])
                group("Sent to Claude", [
                    ("photo", "Each cover you scan"),
                    ("text.bubble", "Each question you ask"),
                    ("books.vertical", "Your books\u{2019} titles and authors")
                ])
                .padding(.top, 36)
                Text("Claude reads the cover, writes the answers and describes what you like to read. Anthropic, which makes Claude, keeps what is sent for 30 days.")
                    .font(Theme.Text.small)
                    .lineHeight(.multiple(factor: 22 / 15))
                    .foregroundStyle(Theme.Colour.muted)
                    .padding(.top, Theme.Gap.l)
                Button { deleting = .first } label: { SettingsRow(icon: "trash", title: "Delete All Books", colour: Theme.Colour.red) }
                    .buttonStyle(.row)
                    .disabled(library.books.isEmpty)
                    .opacity(library.books.isEmpty ? 0.4 : 1)
                    .clipShape(.rect(cornerRadius: Theme.Size.card, style: .continuous))
                    .card()
                    .padding(.top, 36)
            }
            .padding(.horizontal, Theme.Gap.edge)
            .padding(.top, 76)
            .padding(.bottom, Theme.Gap.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .background { Theme.Colour.sky.ignoresSafeArea() }
        .overlay(alignment: .topLeading) { BackButton(action: onBack).padding(.horizontal, Theme.Gap.edge) }
        .confirmationDialog("Delete All Books?", isPresented: asking(.first), titleVisibility: .visible) {
            Button("Delete All Books", role: .destructive) { deleting = .second }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your questions and answers go too.")
        }
        .alert("Are You Sure?", isPresented: asking(.second)) {
            Button("Delete", role: .destructive, action: deleteAll)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can\u{2019}t get them back.")
        }
        .alert("Couldn\u{2019}t Delete Your Books", isPresented: $couldNotDelete) { Button("OK") {} }
    }

    private func group(_ title: String, _ rows: [(icon: String, title: String)]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Gap.m) {
            Text(title)
                .font(Theme.Text.section)
                .foregroundStyle(Theme.Colour.ink)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(rows, id: \.title) { row in
                    if row.title != rows.first?.title { RowLine() }
                    SettingsRow(icon: row.icon, title: row.title)
                }
            }
            .card()
        }
    }

    private func asking(_ step: Deleting) -> Binding<Bool> {
        Binding { deleting == step } set: { if !$0, deleting == step { deleting = nil } }
    }

    private func deleteAll() {
        do { try library.removeAll() } catch { couldNotDelete = true }
    }
}
