import PhotosUI
import SwiftUI

/// The shelf, whatever is open over it, and everything that moves between them.
struct RootView: View {
    private enum Page {
        case book(BookPageModel)
        case unknown(UIImage)
    }

    let library: Library
    let profile: Profile
    let service: any MabelService

    @State private var scan: ScanModel
    @State private var camera = CameraSession()
    @State private var screen = CGSize(width: 402, height: 874)
    @State private var safeTop: CGFloat = 62

    @State private var page: Page?
    @State private var pageShown = false
    @State private var textShown = false
    @State private var profileShown = false
    @State private var settingsShown = false

    @State private var isScanning = false
    /// The camera stays in place until its circle has finished closing.
    @State private var scanMounted = false
    @State private var reveal: CGFloat = 0
    @State private var scanFade = 1.0

    @State private var flight: Flight?
    @State private var awaitsLanding = false
    @State private var hiddenBook: UUID?
    @State private var shelfFrames: [UUID: CGRect] = [:]
    @State private var pageCoverFrame = CGRect.zero

    @State private var picksPhoto = false
    @State private var picked: PhotosPickerItem?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(library: Library, profile: Profile, service: any MabelService) {
        self.library = library
        self.profile = profile
        self.service = service
        _scan = State(initialValue: ScanModel(service: service))
    }

    var body: some View {
        ZStack {
            shelf
            if page != nil { openPage.opacity(pageShown ? 1 : 0) }
            if profileShown {
                ProfileView(profile: profile, library: library, service: service, onSettings: { slide { settingsShown = true } }, onBack: { slide { profileShown = false } })
                    .modifier(SwipeBack { slide { profileShown = false } })
                    .transition(sideways)
            }
            if settingsShown {
                SettingsView(library: library) { slide { settingsShown = false } }
                    .modifier(SwipeBack { slide { settingsShown = false } })
                    .transition(sideways)
            }
            if scanMounted { camera(over: screen) }
            if let flight { FlyingCover(flight: flight) }
            TopButtons(isScanning: isScanning, photo: profile.photo, invites: library.books.isEmpty,
                       onLeft: { if isScanning { picksPhoto = true } else { slide { profileShown = true } } },
                       onRight: { if isScanning { closeCamera() } else { openCamera() } })
                .frame(maxHeight: .infinity, alignment: .top)
                .opacity(buttonsShown ? 1 : 0)
                .allowsHitTesting(buttonsShown)
                .accessibilityHidden(!buttonsShown)
        }
        .allowsHitTesting(flight == nil)
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { measure(proxy) }
                    .onChange(of: proxy.size) { measure(proxy) }
            }
        }
        .preferredColorScheme(isScanning ? .dark : .light)
        .photosPicker(isPresented: $picksPhoto, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in load(item) }
        .onChange(of: camera.frozenAt) { if let frame = camera.frozen, scanMounted { scan.begin(frame.image, frame.cover.quad, fromLibrary: false) } }
        .onChange(of: scenePhase) { _, phase in
            guard scanMounted, scan.found == nil else { return }
            if phase == .active { camera.start() } else if phase == .background { camera.stop() }
        }
        .onAppear { scan.onNamed = named }
        #if DEBUG
        .task { await runLaunchScan() }
        #endif
    }

    private var buttonsShown: Bool { (page == nil && !profileShown) || isScanning }

    private var sideways: AnyTransition { reduceMotion ? .opacity : .move(edge: .trailing) }

    private func slide(_ change: @escaping () -> Void) { withAnimation(.snappy(duration: 0.36), change) }

    private func measure(_ proxy: GeometryProxy) {
        let insets = proxy.safeAreaInsets
        screen = CGSize(width: proxy.size.width + insets.leading + insets.trailing, height: proxy.size.height + insets.top + insets.bottom)
        safeTop = insets.top
    }

    // MARK: Layers

    private var shelf: some View {
        ShelfView(library: library, hiddenBook: hiddenBook, onOpen: open)
            .backgroundPreferenceValue(ShelfFrames.self) { anchors in
                GeometryReader { proxy in
                    let origin = proxy.frame(in: .global).origin
                    let frames = anchors.mapValues { proxy[$0].offsetBy(dx: origin.x, dy: origin.y) }
                    Color.clear.onChange(of: frames, initial: true) { shelfFrames = $1 }
                }
            }
            .accessibilityHidden(page != nil || profileShown || isScanning)
    }

    @ViewBuilder private var openPage: some View {
        switch page {
        case .book(let model):
            BookPageView(model: model, coverHidden: flight != nil, textShown: textShown, onCoverFrame: coverMoved, onBack: closePage)
                .modifier(SwipeBack(action: closePage))
        case .unknown(let cover):
            NotRecognisedView(cover: cover, coverHidden: flight != nil, textShown: textShown, onCoverFrame: coverMoved, onScanAgain: scanAgain, onBack: closePage)
                .modifier(SwipeBack(action: closePage))
        case nil: EmptyView()
        }
    }

    private func camera(over screen: CGSize) -> some View {
        ScanView(scan: scan, camera: camera, coverHidden: flight != nil)
            .mask {
                CircleReveal(centre: CGPoint(x: screen.width - Theme.Gap.edge - Theme.Size.tap / 2, y: safeTop + Theme.Size.tap / 2), progress: reveal)
                    .ignoresSafeArea()
            }
            .opacity(reduceMotion ? Double(reveal) * scanFade : scanFade)
            .allowsHitTesting(isScanning)
    }

    // MARK: Camera

    private func openCamera() {
        if !scanMounted { scan.reset() }
        scanMounted = true
        scanFade = 1
        camera.start()
        scan.warmUp()
        // The camera has to be in place, at the size of the button, before the circle can grow from it.
        Task {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.6, bounce: 0)) {
                reveal = 1
                isScanning = true
            }
        }
    }

    private func closeCamera() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0)) {
            reveal = 0
            isScanning = false
        } completion: {
            // Reopened before it finished closing.
            guard !isScanning else { return }
            unmountCamera()
        }
    }

    private func unmountCamera() {
        scanMounted = false
        reveal = 0
        camera.stop()
        scan.reset()
    }

    private func scanAgain() {
        openCamera()
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            page = nil
            pageShown = false
        }
    }

    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        picked = nil
        camera.stop()
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            guard isScanning else { return }
            await scan.pick(data ?? Data())
        }
    }

    // MARK: From the camera to the page

    private func named(_ answer: Identification, _ found: ScanModel.Found) {
        guard isScanning else { return }
        camera.stop()
        flight = Flight(image: found.flat, light: CoverLight(cover: found.flat), rect: FlatCover.rect(for: found.flat.size, in: screen), standing: 0)
        awaitsLanding = true
        textShown = false
        pageCoverFrame = .zero
        switch answer {
        case .recognised(let facts):
            let model = library.page(for: facts, cover: found.flat, service: service)
            model.start()
            page = .book(model)
        case .unrecognised: page = .unknown(found.flat)
        }
        pageShown = true
        withAnimation(.easeInOut(duration: 0.45)) {
            scanFade = 0
            isScanning = false
        } completion: {
            guard !isScanning else { return }
            unmountCamera()
            scanFade = 1
        }
    }

    /// The page says where its cover belongs as soon as it has been laid out, and the flight sets off for it.
    private func coverMoved(_ frame: CGRect) {
        pageCoverFrame = frame
        guard awaitsLanding, frame.width > 1 else { return }
        awaitsLanding = false
        fly(to: frame) { flight = nil }
        withAnimation(.easeOut(duration: 0.3)) { pageShown = true }
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            textShown = true
        }
    }

    private func fly(to rect: CGRect, then finish: @escaping () -> Void) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.6, bounce: 0.14), completionCriteria: .removed) {
            flight?.rect = rect
            flight?.standing = 1
        } completion: { finish() }
    }

    // MARK: Shelf to page and back

    private func open(_ book: Book) {
        guard page == nil else { return }
        let model = library.page(for: book, service: service)
        textShown = false
        pageCoverFrame = .zero
        if let start = shelfFrames[book.id] {
            hiddenBook = book.id
            flight = Flight(image: model.cover, light: model.light, rect: start, standing: 1)
            awaitsLanding = true
        } else {
            textShown = true
            withAnimation(.easeOut(duration: 0.3)) { pageShown = true }
        }
        page = .book(model)
    }

    private func closePage() {
        guard flight == nil else { return }
        let cover = pageCoverFrame, visible = CGRect(origin: .zero, size: screen)
        if case .book(let model) = page, let id = model.book?.id, let place = shelfFrames[id], visible.intersects(place), visible.intersects(cover) {
            hiddenBook = id
            flight = Flight(image: model.shownCover, light: model.light, rect: cover, standing: 1)
            fly(to: place) {
                hiddenBook = nil
                flight = nil
            }
        }
        withAnimation(.easeOut(duration: 0.28)) { pageShown = false } completion: {
            page = nil
            textShown = false
        }
    }

    #if DEBUG
    /// `-scan <photo>` opens the camera and picks that photo, so the whole flow can be filmed in the simulator.
    /// `-camera` opens the live camera and prints what it sees for 12 seconds, to check a real phone from the Mac.
    private func runLaunchScan() async {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-camera") {
            try? await Task.sleep(for: .seconds(1.5))
            openCamera()
            for second in 1...12 {
                try? await Task.sleep(for: .seconds(1))
                print("camera \(second)s: \(camera.permission), \(camera.framesSeen) frames of \(camera.frameSize), cover \(camera.liveCover != nil), frozen \(camera.frozenAt), open \(isScanning), running \(camera.captureSession.isRunning), interrupted \(camera.captureSession.isInterrupted), app active \(scenePhase == .active), slowest look \(camera.slowestLook)")
            }
            return
        }
        guard let flag = arguments.firstIndex(of: "-scan"), arguments.indices.contains(flag + 1),
              let data = try? Data(contentsOf: URL(filePath: arguments[flag + 1])) else { return }
        try? await Task.sleep(for: .seconds(1.5))
        openCamera()
        try? await Task.sleep(for: .seconds(1.2))
        camera.stop()
        await scan.pick(data)
    }
    #endif
}

/// The usual swipe in from the left edge.
private struct SwipeBack: ViewModifier {
    let action: () -> Void

    func body(content: Content) -> some View {
        content.simultaneousGesture(DragGesture(minimumDistance: 24, coordinateSpace: .global).onEnded { drag in
            if drag.startLocation.x < 28, drag.translation.width > 70, abs(drag.translation.height) < 80 { action() }
        })
    }
}
