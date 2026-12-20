import Foundation

/// What the listener keeps: liked songs, what they played lately, their own playlists and their settings. On the phone
/// only, as JSON in the app's own folder.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var liked: [Track] = []
    @Published private(set) var recent: [Track] = []
    @Published private(set) var playlists: [LocalPlaylist] = []
    /// When each playlist was last played from: the Library puts the latest first.
    @Published private(set) var playedAt: [UUID: Date] = [:]
    /// Playlists pinned to the top of the Library, in the order they were pinned.
    @Published private(set) var pinned: [UUID] = []
    @Published var searchMode: SearchMode = .hybrid { didSet { save() } }
    @Published var autoplay: Bool = true { didSet { save() } }

    private struct Saved: Codable {
        var liked: [Track] = []
        var recent: [Track] = []
        var playlists: [LocalPlaylist] = []
        var searchMode: SearchMode = .hybrid
        var autoplay: Bool = true
        var playedAt: [UUID: Date]? = nil
        var pinned: [UUID]? = nil
    }

    private let file: URL = {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("noctorium.json")
    }()
    private var loading = true

    init() {
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            liked = saved.liked; recent = saved.recent; playlists = saved.playlists
            searchMode = saved.searchMode; autoplay = saved.autoplay
            playedAt = saved.playedAt ?? [:]; pinned = saved.pinned ?? []
        }
        loading = false
    }

    private func save() {
        guard !loading else { return }
        let saved = Saved(liked: liked, recent: recent, playlists: playlists, searchMode: searchMode, autoplay: autoplay, playedAt: playedAt, pinned: pinned)
        if let data = try? JSONEncoder().encode(saved) { try? data.write(to: file, options: .atomic) }
    }

    func isLiked(_ track: Track) -> Bool { liked.contains(track) }

    func toggleLike(_ track: Track) {
        if let i = liked.firstIndex(of: track) { liked.remove(at: i) } else { liked.insert(track, at: 0) }
        save()
    }

    func played(_ track: Track) {
        recent.removeAll { $0 == track }
        recent.insert(track, at: 0)
        recent = Array(recent.prefix(50))
        save()
    }

    func clearHistory() { recent = []; save() }

    /// The account's Jump back in first, the newest across every device, each song as this phone knows it where it does;
    /// then this phone's own.
    func tookFromAccount(_ songs: [Track]) {
        let known = Dictionary(recent.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        let merged = Array((songs.map { known[$0.key] ?? $0 } + recent).filter { seen.insert($0.key).inserted }.prefix(50))
        guard merged.map(\.key) != recent.map(\.key) else { return }
        recent = merged
        save()
    }

    /// The playlists in the Library's order: pinned first, as pinned; then the latest played; the rest as they are.
    var orderedPlaylists: [LocalPlaylist] {
        playlists.enumerated().sorted { a, b in
            let pinA = pinned.firstIndex(of: a.element.id) ?? Int.max, pinB = pinned.firstIndex(of: b.element.id) ?? Int.max
            if pinA != pinB { return pinA < pinB }
            let playedA = playedAt[a.element.id] ?? .distantPast, playedB = playedAt[b.element.id] ?? .distantPast
            if playedA != playedB { return playedA > playedB }
            return a.offset < b.offset
        }.map(\.element)
    }

    /// Moves a playlist up the Library: it was played just now.
    func markPlayed(_ id: UUID) { playedAt[id] = Date(); save() }

    func isPinned(_ id: UUID) -> Bool { pinned.contains(id) }

    func togglePin(_ id: UUID) {
        if let i = pinned.firstIndex(of: id) { pinned.remove(at: i) } else { pinned.append(id) }
        save()
    }

    @discardableResult
    func createPlaylist(_ title: String) -> LocalPlaylist {
        let playlist = LocalPlaylist(title: title.isEmpty ? "New playlist" : title)
        playlists.insert(playlist, at: 0)
        save()
        return playlist
    }

    func add(_ track: Track, to playlist: LocalPlaylist) {
        guard let i = playlists.firstIndex(where: { $0.id == playlist.id }), !playlists[i].tracks.contains(track) else { return }
        playlists[i].tracks.append(track)
        save()
    }

    func remove(at offsets: IndexSet, from playlist: LocalPlaylist) {
        guard let i = playlists.firstIndex(where: { $0.id == playlist.id }) else { return }
        playlists[i].tracks.remove(atOffsets: offsets)
        save()
    }

    func rename(_ playlist: LocalPlaylist, to title: String) {
        guard let i = playlists.firstIndex(where: { $0.id == playlist.id }), !title.isEmpty else { return }
        playlists[i].title = title
        save()
    }

    func delete(_ playlist: LocalPlaylist) {
        playlists.removeAll { $0.id == playlist.id }
        save()
    }

    func playlist(_ id: UUID) -> LocalPlaylist? { playlists.first { $0.id == id } }
}
