import Combine
import Foundation
import SwiftUI

/// A song in a room's queue. `item` tells two of the same song apart.
struct RoomSong: Codable, Equatable {
    var provider: String
    var id: String
    var title: String
    var artist: String?
    var durationMs: Double?
    var artwork: String?
    var url: String
    var item: String

    var track: Track {
        Track(provider: provider, id: id, title: title, artistLine: artist ?? "", artworkUrl: artwork, durationMs: durationMs, sourceUrl: url)
    }
}

/// The room itself. Where its song is, is where it was at `since`, by the server's clock, and worked out from there.
struct Room: Codable, Equatable {
    var hostId: Int
    var everyone: Bool
    var queue: [RoomSong]
    var at: Int
    var playing: Bool
    var positionMs: Double
    var since: Double

    var song: RoomSong? { queue.indices.contains(at) ? queue[at] : nil }

    /// In seconds, as the player counts.
    func position(at serverNow: Double) -> TimeInterval {
        max(0, playing ? positionMs + (serverNow - since) : positionMs) / 1000
    }
}

struct RoomMember: Codable, Identifiable, Equatable {
    var id: Int
    var name: String
    var host: Bool
}

struct RoomView: Codable, Equatable {
    var code: String
    var version: Int
    var room: Room
    var members: [RoomMember]
}

/// The room code in what somebody typed or pasted -- the code, spaced or dashed, or the room's address.
func roomCode(in text: String) -> String? {
    let last = text.trimmingCharacters(in: CharacterSet(charactersIn: "/ \n")).split(separator: "/").last ?? ""
    let code = (last.split(separator: "?").first ?? "").uppercased().filter { $0.isLetter || $0.isNumber }
    return code.count == 6 && code.allSatisfy { "ABCDEFGHJKMNPQRSTUVWXYZ23456789".contains($0) } ? code : nil
}

/// What the player is to do for a room.
enum RoomStep: Equatable { case start(Int), pause, resume, seek(TimeInterval), stop }

/// Keeping one player where the room is: the full Noctorium's TogetherManager, with no player and no clock of its own.
struct RoomSync {
    static let closeEnough: TimeInterval = 0.35
    static let settle: TimeInterval = 3

    private(set) var loaded: String?
    private var wasPlaying = false
    private var seekAt: TimeInterval = 0
    private var measured = true
    private var lag: TimeInterval = 0

    /// `now` is this phone's clock and `serverNow` the server's, in milliseconds since 1970; everything else in seconds.
    mutating func follow(_ room: Room, now nowMs: Double, serverNow: Double, playing: Bool, position: TimeInterval) -> [RoomStep] {
        let now = nowMs / 1000
        guard let song = room.song else {
            let had = loaded != nil
            loaded = nil
            wasPlaying = false
            return had ? [.stop] : []
        }
        let wanted = room.position(at: serverNow)
        if song.item != loaded {
            guard room.playing else {
                let silence = loaded != nil || playing
                wasPlaying = false
                return silence ? [.pause] : []
            }
            loaded = song.item
            wasPlaying = true
            seekAt = now
            measured = true
            return [.start(room.at)]
        }
        var steps: [RoomStep] = []
        if room.playing != wasPlaying {
            wasPlaying = room.playing
            guard room.playing else {
                return abs(position - wanted) > Self.closeEnough ? [.pause, .seek(wanted)] : [.pause]
            }
            seekAt = now - Self.settle
            steps.append(.resume)
        }
        // Paused here alone -- a call, headphones pulled out -- is left paused.
        guard room.playing, playing else { return steps }
        if !measured, now - seekAt > 1.5 {
            lag = min(max(lag + (wanted - position) / 2, 0), 1.5)
            measured = true
        }
        let over = song.durationMs.map { wanted >= $0 / 1000 - 1 } ?? false
        if now - seekAt >= Self.settle, abs(wanted - position) >= Self.closeEnough, !over {
            seekAt = now
            measured = false
            steps.append(.seek(wanted + lag))
        }
        return steps
    }

    mutating func catchUp() { seekAt = 0 }
    mutating func tryAgain() { loaded = nil }
}

/// Listen Together: a room with other people, hearing the same song at the same moment. The queue and the buttons are
/// the room's while in one.
@MainActor
final class Together: ObservableObject {
    static let base = URL(string: "https://listen.noctorium.xyz")!

    @Published private(set) var view: RoomView?
    @Published private(set) var busy = false
    @Published private(set) var live = false
    @Published var message: String?

    private struct Refused: LocalizedError {
        var message: String
        var over: Bool
        var errorDescription: String? { message }
    }

    private let player: Player
    private let account: Account
    private var me = 0
    private var offset: Double = 0
    private var sync = RoomSync()
    private var staying: Task<Void, Never>?
    private var keeping: Task<Void, Never>?
    private var sending: Task<Void, Never>?

    init(player: Player, account: Account) {
        self.player = player
        self.account = account
        player.together = self
    }

    var active: Bool { view != nil }
    var isHost: Bool { view != nil && view?.room.hostId == me }
    var mayControl: Bool { isHost || view?.room.everyone == true }
    var link: URL? { view.map { Self.base.appendingPathComponent($0.code) } }

    var says: String {
        guard let view else { return busy ? "Joining…" : "Hear the same song at the same moment as your friends." }
        guard live else { return "Reconnecting to the room…" }
        let others = view.members.count - 1
        let who = others <= 0 ? "Just you so far. Send the code to your friends." : others == 1 ? "You and 1 other." : "You and \(others) others."
        let controls = isHost && !view.room.everyone ? "You have the controls. Anyone can add songs."
            : mayControl ? "Everyone has the controls." : "The host has the controls. You can add songs."
        return "\(who) \(controls)"
    }

    // MARK: - The server

    private func request(_ method: String, _ path: String, body: [String: Any]? = nil) -> URLRequest {
        var request = URLRequest(url: URL(string: path, relativeTo: Self.base)!)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let token = account.token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    private func ask(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> Data {
        let data: Data, reply: URLResponse
        do {
            (data, reply) = try await URLSession.shared.data(for: request(method, path, body: body))
        } catch let error as URLError where error.code != .cancelled {
            throw ServiceError(message: "The room could not be reached. Check your connection.")
        }
        let status = (reply as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw Self.refusal(status, data) }
        return data
    }

    private static func refusal(_ status: Int, _ data: Data) -> Refused {
        let said = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? String
        return Refused(message: said ?? "Listen Together answered \(status).", over: status == 401 || status == 404)
    }

    private func clockOffset() async throws -> Double {
        var best = Double.infinity
        var found = 0.0
        for _ in 0..<5 {
            let sent = Date().timeIntervalSince1970 * 1000
            let said = try JSONSerialization.jsonObject(with: try await ask("GET", "/api/time")) as? [String: Any]
            let received = Date().timeIntervalSince1970 * 1000
            guard let server = said?["now"] as? Double, received - sent < best else { continue }
            best = received - sent
            found = server - (sent + received) / 2
        }
        return found
    }

    // MARK: - Joining and leaving

    /// A new room, with the song that is on here as its first.
    func start() {
        let on = player.current.map { ($0, player.position) }
        enter(first: on) { [weak self] in
            guard let self else { throw CancellationError() }
            let said = try JSONSerialization.jsonObject(with: try await self.ask("POST", "/api/rooms", body: [:])) as? [String: Any]
            guard let code = said?["code"] as? String else { throw ServiceError(message: "The room could not be made.") }
            return code
        }
    }

    func join(_ text: String) {
        guard let code = roomCode(in: text) else { return message = "A room's code is six letters and numbers." }
        enter(first: nil) { code }
    }

    private func enter(first: (Track, TimeInterval)?, find: @escaping () async throws -> String) {
        leave()
        guard account.signedIn else { return message = "Sign in to your Noctorium account to listen together." }
        busy = true
        message = nil
        staying = Task { [weak self] in
            do {
                try await self?.stay(first: first, find: find)
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.leave()
                self.message = error.localizedDescription
            }
        }
    }

    private func stay(first: (Track, TimeInterval)?, find: () async throws -> String) async throws {
        let said = try JSONSerialization.jsonObject(with: try await ask("GET", "/api/me")) as? [String: Any]
        me = ((said?["user"] as? [String: Any])?["id"] as? Int) ?? 0
        let code = try await find()
        offset = try await clockOffset()
        keeping = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                self?.keep()
            }
        }
        var first = first
        var wait: UInt64 = 1
        while !Task.isCancelled {
            do {
                try await listen(code) { view in
                    wait = 1
                    live = true
                    take(view)
                    if let (track, at) = first, view.room.queue.isEmpty {
                        add(track)
                        if at > 0 { act(["type": "seek", "positionMs": Int(at * 1000)]) }
                    }
                    first = nil
                }
                // The server ends each stream after a few minutes, and is asked for another.
                try await Task.sleep(nanoseconds: 500_000_000)
                continue
            } catch let refused as Refused where refused.over {
                throw refused
            } catch {
                try Task.checkCancellation()
                if view == nil { throw error }
            }
            live = false
            try await Task.sleep(nanoseconds: wait * 1_000_000_000)
            wait = min(wait * 2, 15)
        }
    }

    private func listen(_ code: String, _ told: (RoomView) -> Void) async throws {
        var ask = request("GET", "/api/rooms/\(code)/events")
        // The server says it is there every twenty seconds.
        ask.timeoutInterval = 45
        let (bytes, reply) = try await URLSession.shared.bytes(for: ask)
        let status = (reply as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            var data = Data()
            for try await byte in bytes { data.append(byte) }
            throw Self.refusal(status, data)
        }
        for try await line in bytes.lines {
            if line == "event: ended" { throw Refused(message: "The room has ended.", over: true) }
            guard line.hasPrefix("data: ") else { continue }
            if let view = try? JSONDecoder().decode(RoomView.self, from: Data(line.dropFirst(6).utf8)) { told(view) }
        }
    }

    /// The music plays on here, as this listener's own.
    func leave() {
        staying?.cancel()
        keeping?.cancel()
        staying = nil
        keeping = nil
        if let code = view?.code {
            let goodbye = request("DELETE", "/api/rooms/\(code)")
            Task { _ = try? await URLSession.shared.data(for: goodbye) }
        }
        view = nil
        busy = false
        live = false
        sync = RoomSync()
    }

    // MARK: - In the room

    private func take(_ new: RoomView) {
        if let view, new.version < view.version { return }
        if view?.room.queue != new.room.queue || view?.room.at != new.room.at {
            player.roomQueue(new.room.queue.map(\.track), at: new.room.song == nil ? -1 : new.room.at)
        }
        view = new
        busy = false
        keep()
    }

    /// Makes the player what the room is.
    private func keep() {
        guard let room = view?.room else { return }
        let now = Date().timeIntervalSince1970 * 1000
        for step in sync.follow(room, now: now, serverNow: now + offset, playing: player.isPlaying && !player.isLoading, position: player.exactPosition) {
            switch step {
            case .start(let at): player.roomStart(at)
            case .pause: player.pause()
            case .resume: player.resume()
            case .seek(let seconds): player.roomSeek(to: seconds)
            case .stop: player.pause()
            }
        }
    }

    /// One at a time, so that a room is told things in the order they were pressed.
    private func act(_ action: [String: Any], quietly: Bool = false) {
        guard let code = view?.code else { return }
        let before = sending
        sending = Task {
            await before?.value
            do {
                let view = try JSONDecoder().decode(RoomView.self, from: try await ask("POST", "/api/rooms/\(code)", body: action))
                if self.view?.code == code { take(view) }
            } catch {
                if !quietly { message = error.localizedDescription }
            }
        }
    }

    /// An action only for whoever has the controls.
    func control(_ action: [String: Any]) {
        if mayControl { act(action) } else { message = "Only the host has the controls in this room. You can still add songs." }
    }

    func item(_ index: Int, _ type: String) {
        guard let queue = view?.room.queue, queue.indices.contains(index) else { return }
        control(["type": type, "item": queue[index].item])
    }

    func add(_ track: Track, next: Bool = false, now: Bool = false) {
        var song: [String: Any] = ["provider": track.provider, "id": track.id, "title": track.title, "artist": track.artistLine, "url": track.sourceUrl ?? ""]
        song["durationMs"] = track.durationMs
        song["artwork"] = track.artworkUrl
        act(["type": "add", "track": song, "next": next, "now": now])
    }

    func everyone(_ on: Bool) { act(["type": "everyone", "on": on]) }

    func toggle() {
        guard let room = view?.room else { return }
        if room.song == nil {
            message = "Add a song to start."
        } else if !room.playing {
            control(["type": "play"])
        } else if !player.isPlaying && !player.isLoading {
            // Paused here and not in the room: this listener's own pause, undone.
            if player.error == nil { sync.catchUp(); player.resume() } else { sync.tryAgain(); keep() }
        } else if mayControl {
            act(["type": "pause"])
        } else {
            player.pause()
        }
    }

    func ended() {
        if let item = sync.loaded { act(["type": "ended", "item": item], quietly: true) }
    }
}

/// Listen together, in Library: making or joining a room, and, in one, its code, who is there and whose the controls are.
struct TogetherSection: View {
    @EnvironmentObject private var together: Together
    @EnvironmentObject private var account: Account
    @State private var code = ""

    var body: some View {
        Section {
            Text(account.signedIn || together.active ? together.says : "Rooms are for people with a Noctorium account. Sign in above to make or join one.")
                .font(.subheadline).foregroundStyle(.secondary)
            if let message = together.message { Text(message).font(.subheadline).foregroundStyle(Theme.accent) }
            if let view = together.view {
                Text(view.code).font(.system(.title, design: .monospaced).weight(.bold)).foregroundStyle(Theme.accent).textSelection(.enabled)
                ForEach(view.members) { member in Text(member.host ? "\(member.name) (host)" : member.name) }
                if together.isHost {
                    Toggle("Everyone can play, pause and skip", isOn: Binding(get: { view.room.everyone }, set: { together.everyone($0) }))
                }
                if let link = together.link { ShareLink("Send the link", item: link) }
                Button("Leave", role: .destructive) { together.leave() }
            } else if account.signedIn {
                Button { together.start() } label: { Label("Start a room", systemImage: "person.2.fill") }.disabled(together.busy)
                HStack {
                    TextField("Room code or link", text: $code).textInputAutocapitalization(.characters).autocorrectionDisabled().onSubmit { together.join(code) }
                    Button("Join") { together.join(code) }.disabled(together.busy || code.isEmpty)
                }
            }
        } header: { Text("Listen together") }
    }
}
