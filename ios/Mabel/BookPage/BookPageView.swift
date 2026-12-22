import SwiftUI

/// A book's page, for one just scanned and one from the shelf: cover, facts, summary, then the conversation.
struct BookPageView: View {
    let model: BookPageModel
    /// Leaves the cover's place empty while the scanned cover flies into it.
    var coverHidden = false
    /// Turn on to bring everything but the cover in from below.
    var textShown = true
    /// Opens at the first question rather than the cover.
    var holdsFirstQuestion = false
    /// The cover's place on screen, sent whenever it moves.
    var onCoverFrame: (CGRect) -> Void = { _ in }
    let onBack: () -> Void

    @State private var question = ""
    /// The moment between adding the book and the button leaving.
    @State private var showsAdded = false
    @State private var scroll = PageScroll()
    @State private var titleFoot: CGFloat = 300
    @State private var tallestView: CGFloat = 0
    /// The first exchange held at the top of the screen. Everything from it down has a screen's worth of room.
    @State private var held: BookPageModel.Exchange.ID?
    @FocusState private var isAsking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far below the back button's top edge a held question sits.
    private static let headroom: CGFloat = 74

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    heading
                    summary.rising(textShown, order: 4)
                    conversation
                }
                .padding(.horizontal, Theme.Gap.edge)
                .padding(.top, 18)
                .padding(.bottom, Theme.Gap.xl)
                .coordinateSpace(.named("page"))
                .background(alignment: .top) { light }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: PageScroll.self) { PageScroll($0, titleFoot: titleFoot) } action: { _, now in
                scroll = now
                tallestView = max(tallestView, now.visible)
            }
            .mask { topFade }
            .background { BarLight(light: model.light).frame(maxHeight: .infinity, alignment: .top).background(.white).ignoresSafeArea() }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                QuestionBar(question: $question, isFocused: $isAsking, isBusy: model.isAnswering, onSend: send)
                    .rising(textShown, order: 5)
            }
            .overlay(alignment: .top) { bar.rising(textShown, order: 0) }
            .onChange(of: held) { _, exchange in
                guard let exchange else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.45)) { reader.scrollTo(exchange, anchor: .top) }
            }
        }
        .onAppear {
            model.start()
            if holdsFirstQuestion { held = model.exchanges.first?.id }
        }
        .onDisappear { model.close() }
        .sensoryFeedback(.success, trigger: model.isInLibrary) { $1 }
        .alert("Couldn\u{2019}t Save", isPresented: Binding { model.couldNotSave } set: { _ in model.dismissSaveProblem() }) {
            Button("OK") {}
        } message: {
            Text("This phone may be out of space.")
        }
    }

    // MARK: Top

    private var heading: some View {
        VStack(spacing: 0) {
            CoverView(image: model.cover, artwork: model.showsArtwork ? model.artwork : nil, setting: .page(model.light))
                .frame(width: coverSize.width, height: coverSize.height)
                .task(id: model.artwork != nil && !coverHidden) {
                    // Only once the scan has landed, and after a beat to see it.
                    guard model.artwork != nil, !coverHidden, (try? await Task.sleep(for: .seconds(0.35))) != nil else { return }
                    withAnimation(.smooth(duration: reduceMotion ? 0.3 : 0.9)) { model.showArtwork() }
                }
                .reportingFrame(onCoverFrame)
                .opacity(coverHidden ? 0 : 1)
                .animation(nil, value: coverHidden)
                .accessibilityElement()
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel("Cover of \(model.facts.title)")
                .accessibilityHidden(coverHidden)
            title
                .padding(.top, Theme.Gap.edge)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("page")).maxY } action: { titleFoot = $0 }
                .rising(textShown, order: 1)
            libraryButton
                .rising(textShown, order: 2)
            if !facts.isEmpty {
                FactTiles(facts: facts, tint: model.light.colour(.tint), ink: model.light.colour(.icon))
                    .animation(.smooth(duration: 0.35), value: facts.map(\.value))
                    .padding(.top, Theme.Gap.edge)
                    .rising(textShown, order: 3)
            }
        }
    }

    private var coverSize: CGSize {
        let size = model.shownCover.size
        let shape = size.height > 0 && size.width > 0 ? size.width / size.height : 0.65
        let width = min(180, 217 * shape)
        return CGSize(width: width, height: width / shape)
    }

    private var title: some View {
        VStack(spacing: 2) {
            Text(verbatim: model.facts.title)
                .font(Theme.Text.title)
                .lineHeight(.multiple(factor: 34 / 28))
                .foregroundStyle(Theme.Colour.ink)
                .accessibilityAddTraits(.isHeader)
            if !model.facts.author.isEmpty {
                Text(verbatim: model.facts.author)
                    .font(Theme.Text.large)
                    .lineHeight(.multiple(factor: 24 / 17))
                    .foregroundStyle(Theme.Colour.muted)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    /// Says Added for a moment, then goes: the book is on the shelf.
    @ViewBuilder private var libraryButton: some View {
        if !model.isInLibrary || showsAdded {
            Button(action: add) {
                ZStack {
                    if showsAdded {
                        Label("Added", systemImage: "checkmark").transition(.blurReplace)
                    } else {
                        Text("Add to Library").transition(.blurReplace)
                    }
                }
            }
                .buttonStyle(.action)
                .allowsHitTesting(!showsAdded)
                .padding(.top, Theme.Gap.l)
                .transition(.opacity.combined(with: .scale(0.96)))
        }
    }

    private func add() {
        model.add()
        guard model.isInLibrary else { return }
        withAnimation(.smooth(duration: 0.3)) { showsAdded = true }
        AccessibilityNotification.Announcement("Added to your library").post()
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation(.smooth(duration: 0.35)) { showsAdded = false }
        }
    }

    private var facts: [Fact] {
        if model.isFindingDetails {
            return [Fact(icon: "calendar", value: "", name: "Released"), Fact(icon: "book", value: "", name: "Pages"), Fact(icon: "clock", value: "", name: "To read")]
        }
        var facts: [Fact] = []
        if let date = ReleaseDate.text(model.facts.releaseDate) { facts.append(Fact(icon: "calendar", value: date, name: "Released")) }
        if let pages = model.facts.pages, pages > 0 {
            facts.append(Fact(icon: "book", value: pages.formatted(), name: "Pages"))
            facts.append(Fact(icon: "clock", value: ReadingTime.text(pages: pages), name: "To read"))
        }
        return facts
    }

    // MARK: Words

    private var summary: some View {
        ZStack(alignment: .topLeading) {
            switch model.summaryProgress {
            case .waiting:
                WaitingLines.summary.transition(.opacity)
            case .writing, .done:
                WrittenText(text: model.summary, bullet: model.light.colour(.bullet)).transition(.opacity)
            case .failed(let error):
                TryAgain(message: error.message("write the summary")) { model.retrySummary() }.transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: model.summaryProgress)
        .padding(.top, Theme.Gap.edge)
    }

    private var conversation: some View {
        let start = held.flatMap { id in model.exchanges.firstIndex { $0.id == id } } ?? model.exchanges.count
        return VStack(spacing: 0) {
            exchanges(model.exchanges[..<start])
            exchanges(model.exchanges[start...])
                .frame(minHeight: start < model.exchanges.count ? max(0, tallestView - Self.headroom) : 0, alignment: .top)
        }
    }

    private func exchanges(_ exchanges: ArraySlice<BookPageModel.Exchange>) -> some View {
        VStack(spacing: 0) {
            ForEach(exchanges) { exchange in
                ExchangeView(exchange: exchange, light: model.light, isLast: exchange.id == model.exchanges.last?.id) { model.retryAnswer() }
                    // The scroll target starts above the question, so it stops clear of the top bar.
                    .padding(.top, Self.headroom)
                    .id(exchange.id)
                    .padding(.top, 28 - Self.headroom)
            }
        }
    }

    private func send() {
        let asked = question
        question = ""
        isAsking = false
        model.ask(asked)
        held = model.exchanges.last?.id
    }

    // MARK: Bar and light

    private var bar: some View {
        HStack(spacing: Theme.Gap.s) {
            BackButton(action: onBack)
            HStack(spacing: 10) {
                CoverView(image: model.shownCover, setting: .bar(model.light)).frame(width: 26, height: 40)
                Text(verbatim: model.facts.title)
                    .font(Theme.Text.button)
                    .foregroundStyle(Theme.Colour.ink)
                    .lineLimit(1)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
            .frame(maxWidth: .infinity)
            .opacity(scroll.isPastTitle ? 1 : 0)
            .offset(y: scroll.isPastTitle || reduceMotion ? 0 : 8)
            .animation(.smooth(duration: 0.25), value: scroll.isPastTitle)
            .accessibilityHidden(true)
            Color.clear.frame(width: Theme.Size.tap, height: Theme.Size.tap)
        }
        .padding(.horizontal, Theme.Gap.edge)
    }

    private var light: some View {
        PageLight(light: model.light)
            // More of the same above, for when the page is pulled down.
            .background(alignment: .top) { model.light.colour(.top).frame(height: 500).offset(y: -499) }
            .offset(y: -scroll.top)
            .visualEffect { light, page in
                light.opacity(1 - min(1, max(0, -page.frame(in: .scrollView).minY / 300)))
            }
            .padding(.horizontal, -Theme.Gap.edge)
    }

    /// Lets the page slide away under the top bar instead of running into it.
    private var topFade: some View {
        VStack(spacing: 0) {
            Color.black.opacity(1 - scroll.fade).frame(height: scroll.top + 46)
            LinearGradient(colors: [.black.opacity(1 - scroll.fade), .black], startPoint: .top, endPoint: .bottom).frame(height: 24)
            Color.black
        }
        .ignoresSafeArea()
    }
}

/// The parts of the scroll position the page cares about, so it only redraws when one changes.
private struct PageScroll: Equatable {
    var top: CGFloat = 62
    var visible: CGFloat = 0
    /// 0 at rest, 1 once the page has started to slide under the bar.
    var fade: CGFloat = 0
    var isPastTitle = false

    init() {}

    init(_ geometry: ScrollGeometry, titleFoot: CGFloat) {
        let moved = geometry.contentOffset.y + geometry.contentInsets.top
        top = geometry.contentInsets.top
        visible = geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom
        fade = min(1, max(0, moved / 40))
        isPastTitle = moved + Theme.Size.tap > titleFoot - 20
    }
}
