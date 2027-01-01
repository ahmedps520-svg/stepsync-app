import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The player's own songs, from files and videos.
struct MineView: View {
    @State private var d = Director.shared
    @State private var library = Library.shared
    @State private var files = false
    @State private var photos = false
    @State private var video: PhotosPickerItem?
    @State private var problem: String?
    @State private var renaming: Song?
    @State private var name = ""
    @State private var fetching = false
    private let p = Profile.shared

    private var full: Bool { !Store.shared.unlimited && library.own.count >= Profile.freeOwn }

    var body: some View {
        VStack(spacing: 0) {
            Header(title: "My Music")
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 14) {
                        Text("Step to your own songs").font(.wide(21)).foregroundStyle(.white).multilineTextAlignment(.center)
                        Text("Step Sync listens to the song, finds the beat and the drops, and makes the steps for it. Everything stays on your iPhone.").font(.subheadline).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                        if let w = library.working {
                            VStack(spacing: 9) {
                                Meter(value: w.done, height: 10)
                                Text(w.done < 0.62 ? "Getting the sound…" : "Listening for the beat…").font(.footnote.weight(.bold)).foregroundStyle(.white)
                            }
                            .padding(.vertical, 12)
                        } else if fetching {
                            ProgressView("Getting the video…").tint(.white).foregroundStyle(.white).padding(.vertical, 12)
                        } else {
                            HStack(spacing: 10) {
                                source("Audio file", "MP3, M4A, WAV", "waveform") { files = true }
                                source("From a video", "Out of Photos", "film.fill") { photos = true }
                            }
                        }
                        if !Store.shared.unlimited { Text("\(library.own.count) of \(Profile.freeOwn) free songs used. Pro has no limit.").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65)) }
                    }
                    .padding(20).panel(28)
                    ForEach(library.own) { s in
                        SongRow(song: s, playing: d.tune == s) {
                            d.listen(s)
                            d.chosen = Plan(song: s, level: p.save.settings.level, input: p.save.settings.input)
                        }
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") {
                                name = s.title
                                renaming = s
                            }
                            Menu("World", systemImage: "globe") { ForEach(World.allCases) { w in Button(w.title) { library.change(s, world: w) } } }
                            Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { library.remove(s) } }
                        }
                    }
                    if !library.own.isEmpty { Text("Hold a song to rename it, pick its world or delete it.").font(.caption).foregroundStyle(.white.opacity(0.6)) }
                    Text("Use music you may use. Songs from Apple Music and Spotify are copy protected and can’t be opened here.").font(.caption).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center).padding(.horizontal, 20)
                }
                .padding(.horizontal, 16).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [.audio, .movie, .video, .mpeg4Movie, .quickTimeMovie]) { result in
            switch result {
            case .success(let url): add(url, url.deletingPathExtension().lastPathComponent, secured: true)
            case .failure(let error): problem = error.localizedDescription
            }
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
                    add(movie.url, "My video \(library.own.count + 1)", temporary: true)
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

    private func source(_ title: String, _ text: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button { if full { d.sheet = .pro } else { action() } } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 26, weight: .black)).foregroundStyle(.sync).frame(height: 34)
                Text(title).font(.subheadline.weight(.heavy)).foregroundStyle(.white)
                Text(text).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.65))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 15).background(.white.opacity(0.1), in: .rect(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.25)))
        }
        .buttonStyle(Press())
    }
    private func add(_ url: URL, _ title: String, secured: Bool = false, temporary: Bool = false) {
        Task {
            let access = secured && url.startAccessingSecurityScopedResource()
            defer {
                if access { url.stopAccessingSecurityScopedResource() }
                if temporary { try? FileManager.default.removeItem(at: url) }
            }
            do {
                let song = try await library.add(url, title: title)
                Haptics.success()
                d.listen(song)
                d.chosen = Plan(song: song, level: p.save.settings.level, input: p.save.settings.input)
            } catch {
                Haptics.failure()
                problem = error.localizedDescription
            }
        }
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
