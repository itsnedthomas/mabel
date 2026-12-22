import SwiftUI

/// Where each book's cover is on screen, by book id, so opening one can start from its place.
struct ShelfFrames: PreferenceKey {
    static let defaultValue: [UUID: Anchor<CGRect>] = [:]
    static func reduce(value: inout [UUID: Anchor<CGRect>], nextValue: () -> [UUID: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// The bookshelf. The two round buttons at the top aren't here: whatever sits above this view draws them,
/// in the 44 point spaces left clear at each end of the title.
struct ShelfView: View {
    let library: Library
    /// The book being opened or closed. Its place stays empty while the cover is in flight.
    var hiddenBook: UUID?
    let onOpen: (Book) -> Void

    @State private var width = ShelfLayout.width
    @State private var leaving: Book?
    @State private var couldNotRemove = false

    private var scale: CGFloat { width / ShelfLayout.width }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(ShelfLayout.rows(library.books).enumerated()), id: \.offset) { index, books in
                    ShelfRow(scale: scale) {
                        if library.books.isEmpty, index == 0 { EmptyShelfMessage() } else { row(of: books) }
                    }
                }
            }
            .padding(.top, 43)
            .padding(.bottom, Theme.Gap.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .safeAreaBar(edge: .top) { header }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background { Theme.Colour.sky.ignoresSafeArea() }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { if $0 > 0 { width = $0 } }
        .animation(.snappy, value: library.books.map(\.id))
        .confirmationDialog(leaving.map { "Remove \($0.title)?" } ?? "", isPresented: isLeaving, titleVisibility: .visible, presenting: leaving) { book in
            Button("Remove Book", role: .destructive) { remove(book) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Its questions and answers go too.")
        }
        .alert("Couldn\u{2019}t Remove This Book", isPresented: $couldNotRemove) { Button("OK") {} }
    }

    private var header: some View {
        Text("Mabel")
            .font(Theme.Text.wordmark)
            .foregroundStyle(Theme.Colour.ink)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, Theme.Gap.edge + Theme.Size.tap + Theme.Gap.s)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.tap)
    }

    private func row(of books: [Book]) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(0..<ShelfLayout.across, id: \.self) { place in
                if place > 0 { Spacer(minLength: 0) }
                if books.indices.contains(place) {
                    cover(books[place])
                } else {
                    // Keeps a part-filled shelf in the same places as a full one.
                    Color.clear.frame(width: 100 * scale, height: 1)
                }
            }
        }
        .padding(.horizontal, 32 * scale)
    }

    private func cover(_ book: Book) -> some View {
        let size = ShelfLayout.size(shape: book.coverShape)
        return Button { onOpen(book) } label: {
            SavedCover(book: book, covers: library.covers)
                .frame(width: size.width * scale, height: size.height * scale)
                .anchorPreference(key: ShelfFrames.self, value: .bounds) { [book.id: $0] }
        }
        .buttonStyle(.pressed)
        .opacity(hiddenBook == book.id ? 0 : 1)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 4))
        .contextMenu {
            Button("Remove", systemImage: "trash", role: .destructive) { leaving = book }
        }
        .accessibilityLabel(book.author.isEmpty ? book.title : "\(book.title) by \(book.author)")
        .accessibilityAction(named: "Remove") { leaving = book }
        .id(book.id)
        .transition(.opacity)
    }

    private var isLeaving: Binding<Bool> {
        Binding { leaving != nil } set: { if !$0 { leaving = nil } }
    }

    private func remove(_ book: Book) {
        do { try library.remove(book) } catch { couldNotRemove = true }
    }
}

/// One ledge and what stands on it.
private struct ShelfRow<Content: View>: View {
    let scale: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, minHeight: ShelfLayout.tallest * scale, alignment: .bottom)
                // The books stand a hair into the ledge, so no light shows under them.
                .padding(.bottom, -1)
                .zIndex(1)
            Ledge().padding(.horizontal, 12 * scale)
            Color.clear.frame(height: (ShelfLayout.pitch - ShelfLayout.tallest) * scale - ShelfLayout.ledge + 1)
        }
    }
}

private struct Ledge: View {
    private let shape = RoundedRectangle(cornerRadius: 3)

    var body: some View {
        shape
            .fill(LinearGradient(colors: [.white, Theme.Colour.ledgeFoot], startPoint: .top, endPoint: .bottom))
            .overlay { shape.stroke(Theme.Colour.ink.opacity(0.07), lineWidth: 0.5) }
            .background {
                ZStack {
                    shape.inset(by: 4).fill(Theme.Colour.ink.opacity(0.08)).offset(y: 9).blur(radius: 8)
                    shape.fill(Theme.Colour.ink.opacity(0.08)).offset(y: 1).blur(radius: 0.5)
                }
                .drawnOnce(reach: 32)
            }
            .frame(height: ShelfLayout.ledge)
            .accessibilityHidden(true)
    }
}

private struct EmptyShelfMessage: View {
    var body: some View {
        VStack(spacing: 6) {
            Text("Add Your First Book").font(Theme.Text.title).foregroundStyle(Theme.Colour.ink)
            Text("Tap the plus, then point at a cover.").font(Theme.Text.large).foregroundStyle(Theme.Colour.muted)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Theme.Gap.edge)
        .padding(.bottom, 64)
        .accessibilityElement(children: .combine)
    }
}
