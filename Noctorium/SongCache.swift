import Foundation
import Network

/// Songs kept on the phone once played, so the next play starts at once and needs no signal: on by default, at most
/// `maxBytes`, the songs played longest ago going first.
///
/// AVPlayer does not hand over what it fetched, so a song is fetched a second time to keep it, and only on a network
/// that is neither expensive nor in Low Data Mode: mobile data is never spent twice.
/// shortcut: a second download on Wi-Fi; an AVAssetResourceLoader that writes as it plays would save it.
final class SongCache {
    static let shared = SongCache()
    static let maxBytes: Int64 = 512 * 1024 * 1024
    private static let minBytes: Int64 = 16 * 1024

    private let folder: URL
    private let monitor = NWPathMonitor()
    private var cheap = false

    var on: Bool {
        get { UserDefaults.standard.object(forKey: "songCache") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "songCache") }
    }

    private init() {
        folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("songs", isDirectory: true)
        monitor.pathUpdateHandler = { [weak self] path in self?.cheap = path.status == .satisfied && !path.isExpensive && !path.isConstrained }
        monitor.start(queue: DispatchQueue(label: "noctorium.songcache.network"))
    }

    private func name(_ track: Track) -> String {
        String("\(track.key)".map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : "_" }.prefix(90))
    }

    /// What a song is kept as, by the type the server said it was: AVPlayer reads a file by its extension, and does not
    /// open one without. Nil for a type it is not known to play.
    private static let extensions = ["audio/mp4": "m4a", "audio/x-m4a": "m4a", "audio/mpeg": "mp3", "audio/mp3": "mp3", "audio/aac": "aac", "video/mp4": "mp4"]

    /// The kept song, marked as just played; nil when there is none.
    func file(_ track: Track) -> URL? {
        guard on else { return nil }
        for ext in Set(SongCache.extensions.values) {
            let url = folder.appendingPathComponent(name(track)).appendingPathExtension(ext)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
            return url
        }
        return nil
    }

    /// Fetches `url` into the cache for `track`, in the background, when it is wanted and the network allows.
    func keep(_ track: Track, url: URL, headers: [String: String]) {
        guard on, cheap, url.scheme?.hasPrefix("http") == true, !url.absoluteString.contains(".m3u8"), file(track) == nil else { return }
        let base = folder.appendingPathComponent(name(track))
        var request = URLRequest(url: url)
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        URLSession.shared.downloadTask(with: request) { [weak self] temporary, response, _ in
            guard let self, let temporary,
                  let type = response?.mimeType?.lowercased(), let ext = SongCache.extensions[type] else { return }
            let target = base.appendingPathExtension(ext)
            let size = (try? FileManager.default.attributesOfItem(atPath: temporary.path)[.size] as? Int64) ?? 0
            guard size >= SongCache.minBytes else { return }
            try? FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: target)
            try? FileManager.default.moveItem(at: temporary, to: target)
            self.trim()
        }.resume()
    }

    private func songs() -> [(url: URL, size: Int64, played: Date)] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        return found.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
            return (url, Int64(values.fileSize ?? 0), values.contentModificationDate ?? .distantPast)
        }
    }

    func trim() {
        var total = songs().reduce(0) { $0 + $1.size }
        for song in songs().sorted(by: { $0.played < $1.played }) where total > SongCache.maxBytes {
            if (try? FileManager.default.removeItem(at: song.url)) != nil { total -= song.size }
        }
    }

    var bytes: Int64 { songs().reduce(0) { $0 + $1.size } }

    func clear() {
        songs().forEach { try? FileManager.default.removeItem(at: $0.url) }
    }
}
