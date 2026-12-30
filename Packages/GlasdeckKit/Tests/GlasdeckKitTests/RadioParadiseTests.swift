import Foundation
import Testing
@testable import GlasdeckKit

struct RadioParadiseTests {
    private func answer(cover: String = "covers/l/1.jpg") -> Data {
        Data(#"{"song": [{"title": "Clair de Lune", "artist": "Claude Debussy", "album": "Suite bergamasque", "cover": "\#(cover)", "duration": "312000", "play_time": 1000000000, "rating": null}], "chan": 0}"#.utf8)
    }

    @Test func readsTheSong() throws {
        let song = try #require(try RadioParadise.song(from: answer(), now: Date(timeIntervalSince1970: 1_000_100)))
        #expect(song.title == "Clair de Lune" && song.artist == "Claude Debussy" && song.album == "Suite bergamasque")
        #expect(song.duration == 312 && song.start == Date(timeIntervalSince1970: 1_000_000))
        #expect(song.cover?.absoluteString == "https://img.radioparadise.com/covers/l/1.jpg")
    }

    @Test func leavesOutOldTimes() throws {
        let song = try #require(try RadioParadise.song(from: answer(), now: Date(timeIntervalSince1970: 2_000_000)))
        #expect(song.start == nil && song.duration == nil)
    }

    @Test func coverStaysOnTheServer() throws {
        #expect(try RadioParadise.song(from: answer(cover: "@evil.example/x.jpg"))?.cover == nil)
        #expect(try RadioParadise.song(from: Data(#"{"song": []}"#.utf8)) == nil)
    }
}
