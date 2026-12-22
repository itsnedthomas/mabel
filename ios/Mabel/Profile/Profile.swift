import Foundation
import Observation
import UIKit

/// The reader's own details. Name and photo are optional, and nothing here leaves the phone.
@MainActor
@Observable
final class Profile {
    var name: String { didSet { store.set(name, forKey: Key.name) } }
    /// The photo as it sits in its circle.
    private(set) var photo: UIImage?
    private(set) var framing: PortraitFraming
    /// What Mabel last wrote about this reader, and the shelf it was written from.
    private(set) var note: String
    private(set) var noteShelf: String

    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let photoFile: URL
    @ObservationIgnored private let originalFile: URL

    private enum Key { static let name = "profileName", framing = "profileFraming", note = "readerNote", noteShelf = "readerNoteShelf" }

    init(store: UserDefaults = .standard, folder: URL = .applicationSupportDirectory) {
        self.store = store
        photoFile = folder.appending(path: "Profile.jpg")
        originalFile = folder.appending(path: "ProfileOriginal.jpg")
        name = store.string(forKey: Key.name) ?? ""
        framing = store.data(forKey: Key.framing).flatMap { try? JSONDecoder().decode(PortraitFraming.self, from: $0) } ?? PortraitFraming()
        note = store.string(forKey: Key.note) ?? ""
        noteShelf = store.string(forKey: Key.noteShelf) ?? ""
        photo = FileManager.default.fileExists(atPath: photoFile.path) ? UIImage.reduced(contentsOf: photoFile, side: 720) : nil
    }

    func keep(note: String, for shelf: String) {
        self.note = note
        noteShelf = shelf
        store.set(note, forKey: Key.note)
        store.set(shelf, forKey: Key.noteShelf)
    }

    /// The whole photo, kept so it can be adjusted again.
    var original: UIImage? { UIImage.reduced(contentsOf: originalFile, side: 900) ?? photo }

    func setPhoto(_ image: UIImage, framing: PortraitFraming = PortraitFraming()) throws {
        guard let portrait = Portrait(image) else { throw CocoaError(.fileReadCorruptFile) }
        let kept = framing.kept(for: portrait.shape)
        try save(image, round: portrait.framed(kept), framing: kept)
    }

    func save(_ original: UIImage, round: UIImage, framing: PortraitFraming) throws {
        guard let whole = original.jpegData(compressionQuality: 0.88), let cropped = round.jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: photoFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try whole.write(to: originalFile, options: .atomic)
        try cropped.write(to: photoFile, options: .atomic)
        store.set(try JSONEncoder().encode(framing), forKey: Key.framing)
        self.framing = framing
        photo = round
    }

    func removePhoto() {
        try? FileManager.default.removeItem(at: photoFile)
        try? FileManager.default.removeItem(at: originalFile)
        store.removeObject(forKey: Key.framing)
        framing = PortraitFraming()
        photo = nil
    }
}
