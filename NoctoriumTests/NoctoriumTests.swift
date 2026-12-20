import UIKit
import XCTest
@testable import Noctorium

final class NoctoriumTests: XCTestCase {
    func testAPictureBecomesA256SquareJPEG() throws {
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 300)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 600, height: 300))
        }
        let jpeg = try XCTUnwrap(squareJPEG(wide))
        let back = try XCTUnwrap(UIImage(data: jpeg))
        XCTAssertEqual(back.size.width * back.scale, 256)
        XCTAssertEqual(back.size.height * back.scale, 256)
    }

    func testEveryThemeIsReadAndItsWritingReadsOnItsPage() {
        XCTAssertEqual(NoctoriumTheme.all.count, 45)
        XCTAssertEqual(Set(NoctoriumTheme.all.map(\.key)).count, NoctoriumTheme.all.count)
        for theme in NoctoriumTheme.all {
            let (a, b) = (Theme.luminance(theme.text), Theme.luminance(theme.page))
            XCTAssertGreaterThanOrEqual((max(a, b) + 0.05) / (min(a, b) + 0.05), 4.5, theme.name)
            // Light or dark is what decides whether iOS's own writing is black or white on the page.
            XCTAssertEqual(theme.light, b > 0.18, theme.name)
        }
    }

    @MainActor
    func testJumpBackInFromTheAccountLeadsAndKeepsThisPhonesOwnSongs() {
        let songs = Account.songs(["songs": [
            ["provider": "YOUTUBE_MUSIC", "id": "abc", "title": "Midnight City", "artist": "M83", "sourceUrl": "https://music.youtube.com/watch?v=abc", "durationMs": 243000],
            ["provider": "SOUNDCLOUD", "title": "No id"],
        ]])
        XCTAssertEqual(songs.map(\.key), ["YOUTUBE_MUSIC:abc"])
        XCTAssertEqual(songs.first?.artistLine, "M83")
        XCTAssertEqual(songs.first?.durationMs, 243000)
    }

    func testAScrobbleNeedsLastFmsOwnRule() {
        XCTAssertTrue(scrobbleCounts(heard: 100, duration: 200))
        XCTAssertFalse(scrobbleCounts(heard: 99, duration: 200))
        XCTAssertTrue(scrobbleCounts(heard: 240, duration: 1200))
        XCTAssertFalse(scrobbleCounts(heard: 30, duration: 30))
    }

    func testAListenCountsAfterHalfAMinuteOrHalfAShorterSong() {
        XCTAssertFalse(listenCounts(heard: 29.9, duration: 200))
        XCTAssertTrue(listenCounts(heard: 30, duration: 200))
        XCTAssertTrue(listenCounts(heard: 10, duration: 20))
        XCTAssertFalse(listenCounts(heard: 9.9, duration: 20))
        // A song whose length is not known yet needs the full half minute.
        XCTAssertFalse(listenCounts(heard: 29, duration: 0))
    }

    func testLRCLinesAreReadInTimeOrder() {
        let lines = Lyrics.parseLRC("[00:12.50] second\n[00:01.00] first\nno stamp\n[01:02.00] third")
        XCTAssertEqual(lines.map(\.text), ["first", "second", "third"])
        XCTAssertEqual(lines[2].time, 62, accuracy: 0.01)
        let lyrics = Lyrics(lines: lines, synced: true)
        XCTAssertEqual(lyrics.current(at: 13), 1)
        XCTAssertNil(lyrics.current(at: 0))
    }

    func testTrackReadsTheAPIsShape() throws {
        let json = #"{"key":"YOUTUBE_MUSIC:abc","provider":"YOUTUBE_MUSIC","id":"abc","title":"Song","artists":[{"id":"1","name":"A","provider":"YOUTUBE_MUSIC"},{"id":"2","name":"B","provider":"YOUTUBE_MUSIC"}],"durationMs":201000,"sourceUrl":"https://music.youtube.com/watch?v=abc"}"#
        let track = try JSONDecoder().decode(Track.self, from: Data(json.utf8))
        XCTAssertEqual(track.artistLine, "A, B")
        XCTAssertEqual(track.duration, 201)
        XCTAssertTrue(track.isYouTube)
        // Kept on the phone and read back the same.
        let again = try JSONDecoder().decode(Track.self, from: JSONEncoder().encode(track))
        XCTAssertEqual(again, track)
        XCTAssertEqual(again.artistLine, "A, B")
    }

    func testTheBestAACFormatIsPicked() {
        let formats: [[String: Any]] = [
            ["mimeType": "audio/webm; codecs=\"opus\"", "bitrate": 160_000, "url": "https://x/opus"],
            ["mimeType": "audio/mp4; codecs=\"mp4a.40.2\"", "bitrate": 130_000, "url": "https://x/aac-high"],
            ["mimeType": "audio/mp4; codecs=\"mp4a.40.5\"", "bitrate": 48_000, "url": "https://x/aac-low"],
            ["mimeType": "video/mp4", "bitrate": 900_000, "url": "https://x/video"],
        ]
        XCTAssertEqual(YouTube.pick(formats)?.absoluteString, "https://x/aac-high")
    }

    private func room(playing: Bool = true, at: Int = 0, positionMs: Double = 0, since: Double = 1_000) -> Room {
        let songs = (1...2).map { RoomSong(provider: "YOUTUBE_MUSIC", id: "v\($0)", title: "Song \($0)", artist: "A", durationMs: 200_000, artwork: nil, url: "https://music.youtube.com/watch?v=x", item: "item\($0)") }
        return Room(hostId: 7, everyone: true, queue: songs, at: at, playing: playing, positionMs: positionMs, since: since)
    }

    func testAPlayerIsKeptWhereItsRoomIs() {
        var sync = RoomSync()
        XCTAssertEqual(sync.follow(room(), now: 0, serverNow: 61_000, playing: false, position: 0), [.start(0)])
        XCTAssertEqual(sync.follow(room(), now: 4_000, serverNow: 65_000, playing: true, position: 0.5), [.seek(64)])
        // Not again until it has settled, and not when close.
        XCTAssertEqual(sync.follow(room(), now: 4_500, serverNow: 65_500, playing: true, position: 60), [])
        XCTAssertEqual(sync.follow(room(), now: 8_000, serverNow: 69_000, playing: true, position: 67.8), [])
        // The room's changes are the player's.
        XCTAssertEqual(sync.follow(room(playing: false, positionMs: 30_000), now: 9_000, serverNow: 70_000, playing: true, position: 69), [.pause, .seek(30)])
        XCTAssertEqual(sync.follow(room(positionMs: 30_000, since: 80_000), now: 19_000, serverNow: 80_000, playing: false, position: 30), [.resume])
        // This listener's own pause is left alone.
        XCTAssertEqual(sync.follow(room(positionMs: 30_000, since: 80_000), now: 29_000, serverNow: 90_000, playing: false, position: 30), [])
        XCTAssertEqual(sync.follow(room(at: 1, since: 91_000), now: 30_000, serverNow: 91_000, playing: true, position: 40), [.start(1)])
        XCTAssertEqual(sync.follow(room(playing: false, at: 2), now: 31_000, serverNow: 92_000, playing: true, position: 1), [.stop])
    }

    func testRoomCodesAreReadAsTypedOrPasted() {
        XCTAssertEqual(roomCode(in: " abc def "), "ABCDEF")
        XCTAssertEqual(roomCode(in: "https://listen.noctorium.xyz/abcdef/"), "ABCDEF")
        XCTAssertNil(roomCode(in: "ABCDE0"))
        XCTAssertNil(roomCode(in: ""))
    }

    func testARoomIsReadAsTheServerSaysIt() throws {
        let json = #"{"code":"ABCDEF","version":3,"now":1,"room":{"hostId":7,"everyone":true,"queue":[{"provider":"SOUNDCLOUD","id":"1","title":"T","artist":"A","durationMs":null,"artwork":null,"url":"https://soundcloud.com/a/b","item":"i","by":"Bo"}],"at":0,"playing":true,"positionMs":0,"since":1796000000000},"members":[{"id":7,"name":"Ada","avatar":null,"host":true}]}"#
        let view = try JSONDecoder().decode(RoomView.self, from: Data(json.utf8))
        XCTAssertEqual(view.room.song?.track.title, "T")
        XCTAssertEqual(view.members.first?.host, true)
    }

    // The live services, from wherever the tests run.

    func testLiveSearchFindsSongsOnBothServices() async throws {
        let found = try await API.search("daft punk", mode: .hybrid, kind: .songs)
        XCTAssertFalse(found.tracks.isEmpty)
        XCTAssertTrue(found.tracks.contains { $0.isYouTube })
        XCTAssertTrue(found.tracks.contains { $0.provider == "SOUNDCLOUD" })
    }

    func testLiveYouTubeHandsOverAnAudioAddress() async throws {
        do {
            let stream = try await YouTube.stream("PzYrr7K1dvU")
            XCTAssertEqual(stream.url.host?.hasSuffix("googlevideo.com"), true)
        } catch let error as ServiceError where error.message.contains("not a bot") {
            // A cloud machine's address, which YouTube takes for a bot whatever it is asked; a phone's is not one.
            throw XCTSkip("YouTube asks this machine to sign in: \(error.message)")
        }
    }

    func testPeopleArePutInWords() throws {
        func bo(_ more: String) throws -> Person {
            try JSONDecoder().decode(Person.self, from: Data(#"{"username":"bo","name":"Bo","avatarUrl":null,"private":true,\#(more)}"#.utf8))
        }
        let follower = try bo(#""following":false,"followsYou":true,"friends":false"#)
        XCTAssertEqual(follower.line, "@bo · Follows you")
        XCTAssertEqual(follower.followLabel, "Follow back")
        let friend = try bo(#""following":true,"followsYou":true,"friends":true,"visible":true,"followers":1,"followed":3"#)
        XCTAssertEqual(friend.line, "@bo · Friends")
        XCTAssertEqual(friend.about, "1 follower · follows 3")
    }

    func testLiquidGlassIsKeptAndOnlyDrawnWhereIOSHasIt() {
        defer { UserDefaults.standard.removeObject(forKey: "glass") }
        Appearance().glass = true
        XCTAssertTrue(Appearance().glass)
        XCTAssertEqual(Theme.glass, Theme.glassAvailable)
        Appearance().glass = false
        XCTAssertFalse(Theme.glass)
    }
}
