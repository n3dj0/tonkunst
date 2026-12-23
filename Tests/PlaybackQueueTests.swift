import Foundation

@main struct QueueTests {
    static func track(_ id: Int) -> MediaTrack {
        MediaTrack(id: String(id), title: "Song \(id)", artist: "Artist", album: "Album", duration: 60, fileExtension: "mp3")
    }
    static func main() {
        testQueueSelection()
        testUpcomingEdits()
        var queue = PlaybackQueue()
        assert(queue.advance(repeatMode: .off, afterFinishing: false, canPlay: { _ in true }) == nil)
        for i in 0..<1000 { assert(queue.add(track(i))) }
        assert(!queue.add(track(1000)))
        let first = queue.advance(repeatMode: .off, afterFinishing: false, canPlay: { _ in true })!
        assert(first.track.id == "0" && queue.upcoming.count == 999)
        assert(queue.add(track(0)))
        assert(queue.previous(canPlay: { _ in true }) == nil)
        for _ in 0..<110 { _ = queue.advance(repeatMode: .off, afterFinishing: false, canPlay: { _ in true }) }
        assert(queue.history.count == 100 && queue.history.first?.track.id == "109")
        assert(queue.history.last?.track.id == "10")
        let current = queue.current!
        assert(queue.advance(repeatMode: .one, afterFinishing: true, canPlay: { _ in true })?.id == current.id)
        assert(queue.history.count == 100)
        assert(queue.advance(repeatMode: .one, afterFinishing: false, canPlay: { _ in true })?.id != current.id)
        assert(queue.previous(canPlay: { _ in true })?.id == current.id)
        let last = queue.upcoming.last!
        queue.playNext(last.id)
        assert(queue.upcoming.first?.id == last.id)
        queue.removeUpcoming([last.id])
        assert(!queue.upcoming.contains { $0.id == last.id })
        assert(queue.add(current.track, playNext: true))
        assert(queue.upcoming.first?.track.id == current.track.id && queue.upcoming.first?.id != current.id)
        let ids = Set(queue.upcoming.map(\.id))
        queue.shuffle()
        assert(ids == Set(queue.upcoming.map(\.id)))
        queue = PlaybackQueue()
        queue.start(QueueEntry(track: track(1)))
        assert(queue.advance(repeatMode: .off, afterFinishing: true, canPlay: { _ in true }) == nil)
        assert(queue.advance(repeatMode: .all, afterFinishing: true, canPlay: { _ in true })?.track.id == "1")
        queue = PlaybackQueue()
        assert(queue.add(track(1)) && queue.add(track(2)))
        assert(queue.advance(repeatMode: .off, afterFinishing: true, canPlay: { $0.id == "2" })?.track.id == "2")
        assert(queue.upcoming.first?.track.id == "1" && queue.history.isEmpty)
        assert(queue.advance(repeatMode: .all, afterFinishing: true, canPlay: { _ in false }) == nil)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = QueueStorage(fileURL: directory.appendingPathComponent("queues.json"))
        var saved = PlaybackQueue()
        var song = track(7)
        song.streamURL = URL(string: "https://music.example/Audio/7/universal?api_key=secret-token")
        saved.start(QueueEntry(track: song))
        saved.start(QueueEntry(track: track(8)))
        assert(saved.add(song) && saved.add(song))
        let replayed = saved.history[0]
        assert(saved.select(replayed.id, canPlay: { _ in true })?.id == replayed.id)
        do {
            try storage.save(saved, account: "account-a")
            try storage.save(PlaybackQueue(), account: "account-b")
            let restored = try storage.load(account: "account-a", token: "new-token")
            assert(restored.current?.id == saved.current?.id)
            assert(restored.history.map(\.id) == saved.history.map(\.id))
            assert(restored.upcoming.map(\.id) == saved.upcoming.map(\.id))
            assert(restored.upcoming[0].track.streamURL!.absoluteString.contains("api_key=new-token"))
            let json = try String(contentsOf: storage.fileURL, encoding: .utf8)
            assert(!json.contains("secret-token") && !json.contains("new-token"))
            let other = try storage.load(account: "account-b", token: nil)
            assert(other.current == nil && other.upcoming.isEmpty)
            var edited = restored
            edited.removeUpcoming([edited.upcoming[0].id])
            try storage.save(edited, account: "account-a")
            let reread = try storage.load(account: "account-a", token: nil)
            assert(reread.upcoming.count == 1)
            try Data("invalid archive".utf8).write(to: storage.fileURL)
            do { try storage.save(saved, account: "account-a"); assertionFailure("Corrupt data must not be overwritten") }
            catch { }
        } catch { fatalError("Persistence test failed: \(error)") }
        print("Queue persistence tests passed: restoration, occurrence identities, account isolation, edits, credential stripping and corrupt storage.")
        print("Queue tests passed: limits, history, duplicates, ordering, removal, shuffle, repeat and unavailable songs.")
    }

    static func testUpcomingEdits() {
        var queue = PlaybackQueue()
        let played = QueueEntry(track: track(1))
        let current = QueueEntry(track: track(2))
        queue.start(played)
        queue.start(current)
        assert(queue.add([track(3), track(4), track(3), track(5)]))
        assert(queue.upcoming.map(\.track.id) == ["3", "4", "3", "5"])
        let original = queue.upcoming
        let ids = original.map(\.id)
        assert(Set(ids).count == ids.count)

        // Native list moves use the destination before removing source rows.
        queue.moveUpcoming(from: [0], to: 4, in: original)
        assert(queue.upcoming.map(\.id) == [ids[1], ids[2], ids[3], ids[0]])
        queue.moveUpcoming(from: [1, 3], to: 0, in: queue.upcoming)
        assert(queue.upcoming.map(\.id) == [ids[2], ids[0], ids[1], ids[3]])
        queue.playNext(ids[3])
        assert(queue.upcoming.map(\.id) == [ids[3], ids[2], ids[0], ids[1]])
        queue.removeUpcoming([ids[0], ids[1], current.id])
        assert(queue.upcoming.map(\.id) == [ids[3], ids[2]])
        assert(queue.current?.id == current.id && queue.history.first?.id == played.id)

        let displayed = queue.upcoming
        let next = queue.advance(repeatMode: .off, afterFinishing: false, canPlay: { _ in true })
        assert(next?.id == ids[3])
        assert(queue.add(track(6)))
        let changed = queue.upcoming.map(\.id)
        queue.moveUpcoming(from: [0], to: 2, in: displayed)
        queue.moveUpcoming(from: [2], to: 0, in: queue.upcoming)
        queue.removeUpcoming([ids[3]])
        queue.playNext(ids[3])
        assert(queue.upcoming.map(\.id) == changed && queue.current?.id == next?.id)

        queue.clearUpcoming()
        assert(queue.upcoming.isEmpty && queue.current?.id == next?.id)
        assert(queue.history.map(\.id) == [current.id, played.id])
        queue.removeFromHistory([played.id])
        assert(queue.history.map(\.id) == [current.id])
        assert(queue.add(Array(repeating: track(7), count: PlaybackQueue.upcomingLimit - 1)))
        assert(!queue.add([track(8), track(9)]))
        assert(queue.add(track(10), playNext: true))
        assert(queue.upcoming.first?.track.id == "10" && queue.isFull)
        print("Queue edit tests passed: ordered additions, moves, duplicates, stale gestures, clearing and capacity.")
    }

    static func testQueueSelection() {
        var queue = PlaybackQueue()
        let oldest = QueueEntry(track: track(1))
        let replayed = QueueEntry(track: track(2))
        let duplicate = QueueEntry(track: track(2))
        let previousCurrent = QueueEntry(track: track(3))
        for entry in [oldest, replayed, duplicate, previousCurrent] { queue.start(entry) }
        for i in 0..<PlaybackQueue.upcomingLimit { assert(queue.add(track(i))) }
        let upcomingIDs = queue.upcoming.map(\.id)

        // Replay an older occurrence even with a full upcoming queue, retaining other copies.
        assert(queue.select(replayed.id, canPlay: { _ in true })?.id == replayed.id)
        assert(queue.current?.id == replayed.id)
        assert(queue.history.map(\.id) == [previousCurrent.id, duplicate.id, oldest.id])
        assert(queue.upcoming.map(\.id) == upcomingIDs)

        // Selecting the current occurrence must not duplicate it in history.
        assert(queue.select(replayed.id, canPlay: { _ in true })?.id == replayed.id)
        assert(queue.history.map(\.id) == [previousCurrent.id, duplicate.id, oldest.id])

        // Repeatedly replaying history moves each selected occurrence instead of copying it.
        assert(queue.select(duplicate.id, canPlay: { _ in true })?.id == duplicate.id)
        assert(queue.history.map(\.id) == [replayed.id, previousCurrent.id, oldest.id])
        assert(queue.select(replayed.id, canPlay: { _ in true })?.id == replayed.id)
        assert(queue.history.map(\.id) == [duplicate.id, previousCurrent.id, oldest.id])

        // Unavailable or stale selections leave every part of the queue intact.
        assert(queue.select(oldest.id, canPlay: { _ in false }) == nil)
        assert(queue.select(upcomingIDs[0], canPlay: { _ in false }) == nil)
        assert(queue.select(UUID(), canPlay: { _ in true }) == nil)
        assert(queue.current?.id == replayed.id)
        assert(queue.history.map(\.id) == [duplicate.id, previousCurrent.id, oldest.id])
        assert(queue.upcoming.map(\.id) == upcomingIDs)

        // Upcoming selections consume only the selected occurrence, preserving the rest.
        let selectedUpcoming = upcomingIDs[10]
        assert(queue.select(selectedUpcoming, canPlay: { _ in true })?.id == selectedUpcoming)
        assert(queue.current?.id == selectedUpcoming)
        assert(queue.history.map(\.id) == [replayed.id, duplicate.id, previousCurrent.id, oldest.id])
        assert(queue.upcoming.map(\.id) == upcomingIDs.filter { $0 != selectedUpcoming })
        print("Queue selection tests passed: replay, occurrence identities, current selection, full queue, unavailable songs and upcoming order.")
    }
}
