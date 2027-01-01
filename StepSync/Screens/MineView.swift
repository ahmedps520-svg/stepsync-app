import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The player's own songs, from files and videos.
struct MineView: View {
    @State private var d = Director.shared
    @State private var library = Library.shared
    @State private var copies = false
    @State private var photos = false
    @State private var video: PhotosPickerItem?
    @State private var problem: String?
    @State private var renaming: Song?
    @State private var name = ""
    @State private var fetching = false
    private let p = Profile.shared

    private var full: Bool { !Store.shared.unlimited && library.own.count >= Profile.freeOwn }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Header(title: "My music").padding(.bottom, -4)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(library.own) { s in
                        HStack(spacing: 14) {
                            SongRow(song: s, playing: d.tune == s) {
                                Haptics.select()
                                d.listen(s)
                                d.chosen = Plan(song: s, level: p.save.settings.level, input: p.save.settings.input)
                            }
                            Menu {
                                Button("Rename") {
                                    name = s.title
                                    renaming = s
                                }
                                Menu("Place") { ForEach(Tour.worlds) { w in Button(w.title) { library.change(s, world: w) } } }
                                Button("Delete", role: .destructive) {
                                    withAnimation { library.remove(s) }
                                    arrange()
                                }
                            } label: { Icon(.more).fill(Color.soft).frame(width: 24, height: 24).frame(width: 44, height: 44) }
                            .accessibilityLabel("Edit \(s.title)")
                        }
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            VStack(alignment: .leading, spacing: 16) {
                if library.own.isEmpty { Text("Step to your own music. Choose a song or a video with a clear beat. Step Sync listens to it on your iPhone and makes the steps.").font(.text(22)) }
                if let w = library.working {
                    Text(w.done < 0.62 ? "Getting the sound" : "Listening for the beat").font(.text(24))
                    Meter(value: w.done, height: 14)
                } else if fetching {
                    Text("Getting the file").font(.text(24))
                } else {
                    MainButton("Add a song") { if full { d.sheet = .pro } else { copies = true } }
                    MainButton("Add from a video", .violet) { if full { d.sheet = .pro } else { photos = true } }
                }
                Text("Songs from Apple Music and Spotify are copy protected and can’t be opened.\(Store.shared.unlimited ? "" : " \(library.own.count) of \(Profile.freeOwn) free songs used.")").font(.text(17)).foregroundStyle(Color.soft)
            }
            .padding(.horizontal, 24).padding(.top, library.own.isEmpty ? 50 : 20).padding(.bottom, 10).based()
        }
        .background { if !library.own.isEmpty { Color(hex: 0x0d0622).opacity(0.9).ignoresSafeArea() } }
        .onAppear { arrange() }
        .sheet(isPresented: $copies) {
            FilePicker { url in
                copies = false
                if let url { add(url, url.deletingPathExtension().lastPathComponent) }
            }
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $photos, selection: $video, matching: .videos, preferredItemEncoding: .current)
        .onChange(of: video) { _, item in
            guard let item else { return }
            video = nil
            fetching = true
            Task {
                defer { fetching = false }
                do {
                    guard let movie = try await item.loadTransferable(type: Movie.self) else { throw Importer.Problem.unreadable }
                    fetching = false
                    add(movie.url, "My video \(library.own.count + 1)")
                } catch { problem = error.localizedDescription }
            }
        }
        .alert("That didn’t work", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) { Button("OK") {} } message: { Text(problem ?? "") }
        .alert("Name of the song", isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } }) {
            TextField("Name", text: $name)
            Button("Save") { if let s = renaming { library.change(s, title: name) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// A giant dances on the page while it is empty.
    private func arrange() { d.show.shot = library.own.isEmpty ? .mine : .plain }
    /// `url` is a copy that is not needed afterwards.
    private func add(_ url: URL, _ title: String) {
        Task {
            defer { try? FileManager.default.removeItem(at: url) }
            do {
                let song = try await library.add(url, title: title)
                Haptics.success()
                arrange()
                d.listen(song)
                d.chosen = Plan(song: song, level: p.save.settings.level, input: p.save.settings.input)
            } catch {
                Haptics.failure()
                problem = error.localizedDescription
            }
        }
    }
}

/// Apple's window for the Files app. It hands over a copy, and gets a file that
/// is still in iCloud by itself.
struct FilePicker: UIViewControllerRepresentable {
    /// Gets nil when the player closes the window.
    var picked: (URL?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(picked) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let c = UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .movie, .video, .mpeg4Movie, .quickTimeMovie], asCopy: true)
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: UIDocumentPickerViewController, context: Context) { context.coordinator.picked = picked }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var picked: (URL?) -> Void
        init(_ picked: @escaping (URL?) -> Void) { self.picked = picked }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { picked(urls.first) }
        func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { picked(nil) }
    }
}

/// A copy of a video from Photos. Only its sound is kept.
struct Movie: Transferable {
    var url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { got in
            let copy = URL.temporaryDirectory.appending(path: UUID().uuidString + "." + (got.file.pathExtension.isEmpty ? "mov" : got.file.pathExtension))
            try FileManager.default.copyItem(at: got.file, to: copy)
            return Movie(url: copy)
        }
    }
}
