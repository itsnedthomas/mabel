import SwiftUI

@main
struct MabelApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let screen = SampleScreen(arguments: ProcessInfo.processInfo.arguments) { screen } else { root }
            #else
            root
            #endif
        }
    }

    @ViewBuilder private var root: some View {
        if let library = Self.library {
            RootView(library: library, profile: Self.profile, service: Self.service)
        } else {
            ContentUnavailableView("Mabel Can\u{2019}t Open Your Library", systemImage: "books.vertical",
                                   description: Text("This phone may be out of space. Free some up, then open Mabel again."))
        }
    }

    @MainActor private static let library = try? Library.onThisPhone()
    @MainActor private static let profile = Profile()

    private static let service: any MabelService = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-sampleService") { return SampleService() }
        #endif
        return MabelAPI()
    }()
}
