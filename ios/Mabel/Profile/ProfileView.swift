import PhotosUI
import SwiftUI

struct ProfileView: View {
    @Bindable var profile: Profile
    let library: Library
    let onSettings: () -> Void
    let onBack: () -> Void
    @State private var note: ReaderNote

    init(profile: Profile, library: Library, service: any MabelService, onSettings: @escaping () -> Void, onBack: @escaping () -> Void) {
        self.profile = profile
        self.library = library
        self.onSettings = onSettings
        self.onBack = onBack
        _note = State(initialValue: ReaderNote(profile: profile, library: library, service: service))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Gap.xl) {
                VStack(spacing: 0) {
                    ProfilePhoto(profile: profile)
                    ProfileName(name: $profile.name).padding(.top, Theme.Gap.edge)
                }
                FactTiles(facts: facts, tint: Theme.Colour.tint, ink: Theme.Colour.tintIcon)
                ReaderNoteView(note: note, hasBooks: !library.books.isEmpty).padding(.horizontal, Theme.Gap.xs)
            }
            .padding(.horizontal, Theme.Gap.edge)
            .padding(.top, 50)
            .padding(.bottom, Theme.Gap.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background { DriftingLight().ignoresSafeArea() }
        .overlay(alignment: .top) {
            HStack {
                BackButton(action: onBack)
                Spacer()
                GlassButton(icon: "gearshape", name: "Settings", action: onSettings)
            }
            .padding(.horizontal, Theme.Gap.edge)
        }
    }

    private var facts: [Fact] {
        let figures = library.figures, hours = figures.hours
        return [
            Fact(icon: "book.closed", value: figures.books.formatted(), name: figures.books == 1 ? "Book" : "Books"),
            Fact(icon: "book", value: figures.pages.formatted(), name: "Pages"),
            Fact(icon: "clock", value: hours.formatted(), name: hours == 1 ? "Hour" : "Hours")
        ]
    }
}

private struct ProfileName: View {
    @Binding var name: String
    @FocusState private var isEditing: Bool

    var body: some View {
        TextField("Add Your Name", text: $name, prompt: Text("Add Your Name").foregroundStyle(Theme.Colour.muted))
            .font(Theme.Text.title)
            .foregroundStyle(Theme.Colour.ink)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.6)
            .textContentType(.name)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .focused($isEditing)
            .onChange(of: isEditing) { if !isEditing { name = name.trimmingCharacters(in: .whitespacesAndNewlines) } }
            .frame(minHeight: Theme.Size.tap)
            .padding(.horizontal, Theme.Gap.m)
            .background {
                RoundedRectangle(cornerRadius: Theme.Gap.m, style: .continuous).fill(.white.opacity(isEditing ? 0.7 : 0))
            }
            // The field is taller than the name it shows, so the name stays where it was drawn.
            .padding(.vertical, -5)
            .accessibilityLabel("Your name")
    }
}

private struct ProfilePhoto: View {
    let profile: Profile
    @State private var isChoosing = false
    @State private var picked: PhotosPickerItem?
    @State private var couldNotUse = false
    @State private var adjusting: Adjusting?

    private struct Adjusting: Identifiable {
        let id = UUID()
        let photo: UIImage
        let framing: PortraitFraming
    }

    var body: some View {
        Group {
            if profile.photo == nil {
                Button { isChoosing = true } label: { picture }.accessibilityLabel("Add Photo")
            } else {
                Menu {
                    Button("Adjust Photo", systemImage: "crop") {
                        if let original = profile.original { adjusting = Adjusting(photo: original, framing: profile.framing) }
                    }
                    Button("Choose Photo", systemImage: "photo") { isChoosing = true }
                    Button("Remove Photo", systemImage: "trash", role: .destructive) { profile.removePhoto() }
                } label: { picture }
                .accessibilityLabel("Edit Photo")
            }
        }
        .buttonStyle(.pressed)
        .photosPicker(isPresented: $isChoosing, selection: $picked, matching: .images)
        .task(id: picked) { await use(picked) }
        .sheet(item: $adjusting) { item in
            AdjustPhoto(photo: item.photo, framing: item.framing) { round, framing in
                do { try profile.save(item.photo, round: round, framing: framing) } catch { couldNotUse = true }
            }
        }
        .alert("Couldn\u{2019}t Use That Photo", isPresented: $couldNotUse) { Button("OK") {} }
    }

    private var picture: some View {
        ProfilePicture(photo: profile.photo, size: Theme.Size.photo)
            .background {
                Circle().fill(.white).padding(-5)
                    .background {
                        ZStack {
                            Circle().fill(Theme.Colour.ink.opacity(0.24)).padding(1).offset(y: 18).blur(radius: 17)
                            Circle().fill(Theme.Colour.ink.opacity(0.1)).padding(-5).offset(y: 2).blur(radius: 2)
                        }
                        .drawnOnce(reach: 64)
                    }
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "pencil")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.Colour.ink)
                    .frame(width: 32, height: 32)
                    .background {
                        Circle().fill(.white)
                            .shadow(color: Theme.Colour.ink.opacity(0.06), radius: 0.5)
                            .shadow(color: Theme.Colour.ink.opacity(0.16), radius: 4, y: 3)
                    }
            }
            .contentShape(Circle())
    }

    private func use(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let image = await Self.reduced(data) else { throw CocoaError(.fileReadCorruptFile) }
            adjusting = Adjusting(photo: image, framing: PortraitFraming())
        } catch is CancellationError {
        } catch {
            couldNotUse = true
        }
        picked = nil
    }

    @concurrent private static func reduced(_ data: Data) async -> UIImage? { UIImage.reduced(from: data, side: 900) }
}

/// The round photo, or a plain person when there isn't one. The shelf's profile button uses it too.
struct ProfilePicture: View {
    let photo: UIImage?
    let size: CGFloat

    var body: some View {
        ZStack {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                Theme.Colour.tint
                Image(systemName: "person").font(.system(size: size * 0.42, weight: .regular)).foregroundStyle(Theme.Colour.tintIcon)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

/// Soft colour moving slowly behind the photo.
private struct DriftingLight: View {
    @State private var hasDrifted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LinearGradient(stops: [
            .init(color: Theme.Colour.profileTop, location: 0),
            .init(color: Theme.Colour.ground, location: 460 / 520)
        ], startPoint: .top, endPoint: .bottom)
        .frame(height: 520)
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                blob(Theme.Colour.drift, CGRect(x: -70, y: -60, width: 280, height: 280), blur: 56, drift: CGSize(width: 34, height: 18))
                blob(Theme.Colour.driftWarm, CGRect(x: 220, y: -50, width: 240, height: 240), blur: 56, drift: CGSize(width: -30, height: 24))
                blob(Theme.Colour.driftPale, CGRect(x: 120, y: 140, width: 190, height: 150), blur: 48, drift: CGSize(width: 26, height: -16))
            }
        }
        .clipped()
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.Colour.ground)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { hasDrifted = true }
        }
    }

    private func blob(_ colour: Color, _ frame: CGRect, blur: CGFloat, drift: CGSize) -> some View {
        Capsule().fill(colour)
            .frame(width: frame.width, height: frame.height)
            .blur(radius: blur)
            .drawnOnce(reach: blur * 2.5)
            .offset(x: frame.minX + (hasDrifted ? drift.width : 0), y: frame.minY + (hasDrifted ? drift.height : 0))
    }
}
