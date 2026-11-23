import XCTest
import Darwin
@testable import FanStage

@MainActor final class FanStageTests: XCTestCase {
    func testCommunityAndMessages() {
        let store = FanStore()
        let post = store.posts[0]
        store.toggleLike(post.id)
        XCTAssertTrue(store.posts[0].liked)
        store.comment(post.id, text: "  Hello  ")
        XCTAssertEqual(store.posts[0].comments, ["Hello"])
        store.send(post.artist, text: " Hi ")
        XCTAssertEqual(store.conversations[post.artist.id]?.last?.text, "Hi")
    }
    func testChatOrdersAndDeduplicatesAndIgnoresOtherRooms() {
        let chat = ChatSession(room: "studio-session")
        func row(_ n: Int, room: String = "studio-session") -> ServerMessage {
            ServerMessage(roomId: room, messageId: "\(n)", clientMessageId: nil, serverSequence: n, text: "\(n)", isOwn: false, sentAt: "")
        }
        chat.merge(row(2))
        XCTAssertTrue(chat.gapUnresolved)
        chat.merge(row(1, room: "other-room"))
        XCTAssertTrue(chat.gapUnresolved)
        chat.merge(row(1))
        chat.merge(row(2))
        XCTAssertEqual(chat.messages.map(\.serverSequence), [1, 2])
        XCTAssertFalse(chat.gapUnresolved)
    }
    func testAckResolvesPendingByClientID() {
        let chat = ChatSession(room: "studio-session")
        chat.connect(base: URL(string: "http://127.0.0.1:1")!, token: "test-token")
        chat.send("hello")
        let id = chat.pending[0].id
        chat.merge(ServerMessage(roomId: "studio-session", messageId: "server", clientMessageId: id, serverSequence: 1, text: "hello", isOwn: true, sentAt: ""))
        XCTAssertTrue(chat.pending.isEmpty)
        XCTAssertEqual(chat.messages.count, 1)
    }
    func testPlaybackSessionReleasesPlayerItem() {
        let session = PlaybackSession()
        guard let url = Bundle.main.url(forResource: "demo", withExtension: "mp4") else { return XCTFail("Missing demo video") }
        session.load(url)
        XCTAssertNotNil(session.player.currentItem)
        session.setSpeed(1.5)
        XCTAssertEqual(session.speed, 1.5)
        session.stop()
        XCTAssertNil(session.player.currentItem)
        XCTAssertFalse(session.isBuffering)
    }
    func testLocalServerIntegrationWhenConfigured() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let endpoint = environment["FANSTAGE_TEST_URL"], let token = environment["FANSTAGE_TEST_TOKEN"], let url = URL(string: endpoint) else { throw XCTSkip("Isolated local server not configured") }
        let chat = ChatSession(room: "ios-integration")
        defer { chat.stop() }
        chat.connect(base: url, token: token)
        for _ in 0..<100 where chat.status != "Connected" { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertEqual(chat.status, "Connected")
        let value = UUID().uuidString
        chat.send(value)
        for _ in 0..<100 where !chat.pending.isEmpty { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertTrue(chat.pending.isEmpty)
        XCTAssertTrue(chat.messages.contains { $0.text == value && $0.isOwn })
        chat.suspend()
        let delayed = UUID().uuidString
        chat.send(delayed)
        let stableID = try XCTUnwrap(chat.pending.first?.id)
        chat.reconnect()
        for _ in 0..<100 where !chat.pending.isEmpty { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertTrue(chat.pending.isEmpty)
        XCTAssertEqual(chat.messages.filter { $0.clientMessageId == stableID && $0.text == delayed }.count, 1)
    }
    func testHLSWhenConfigured() async throws {
        guard let address = ProcessInfo.processInfo.environment["FANSTAGE_TEST_HLS"], let url = URL(string: address) else { throw XCTSkip("HLS fixture server not configured") }
        let session = PlaybackSession()
        defer { session.stop() }
        session.load(url)
        for _ in 0..<150 where session.player.currentItem?.status != .readyToPlay { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertEqual(session.player.currentItem?.status, .readyToPlay)
        XCTAssertNil(session.error)
        for _ in 0..<100 where session.subtitles.isEmpty { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertFalse(session.subtitles.isEmpty)
        session.selectSubtitle(0)
        XCTAssertEqual(session.selectedSubtitle, 0)
        for _ in 0..<100 where session.player.currentTime().seconds < 0.1 { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertGreaterThan(session.player.currentTime().seconds, 0.1)
    }
    func testRoomSessionRetainsPendingAcrossNavigation() {
        let store = FanStore()
        let first = store.chat(for: "studio-session")
        first.connect(base: URL(string: "http://127.0.0.1:1")!, token: "test-token")
        first.send("Waiting")
        let id = first.pending[0].id
        first.suspend()
        XCTAssertTrue(first.pending[0].uncertain)
        XCTAssertTrue(first === store.chat(for: "studio-session"))
        XCTAssertEqual(store.chat(for: "studio-session").pending.first?.id, id)
        XCTAssertTrue(store.chat(for: "other-room").pending.isEmpty)
    }
    func testLostAcknowledgementWhenConfigured() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let address = env["FANSTAGE_TEST_ACK_PROXY"], let token = env["FANSTAGE_TEST_TOKEN"], let url = URL(string: address) else { throw XCTSkip("ACK loss proxy not configured") }
        let chat = ChatSession(room: "ios-ack-loss")
        defer { chat.stop() }
        chat.connect(base: url, token: token)
        for _ in 0..<100 where chat.status != "Connected" { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertEqual(chat.status, "Connected")
        let value = UUID().uuidString
        chat.send(value)
        let id = try XCTUnwrap(chat.pending.first?.id)
        for _ in 0..<150 where chat.pending.first?.uncertain != true { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertEqual(chat.pending.first?.id, id)
        XCTAssertEqual(chat.pending.first?.uncertain, true)
        chat.retry(id)
        for _ in 0..<100 where !chat.pending.isEmpty { try await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertTrue(chat.pending.isEmpty)
        XCTAssertEqual(chat.messages.filter { $0.clientMessageId == id && $0.text == value }.count, 1)
        let directAddress = try XCTUnwrap(env["FANSTAGE_TEST_URL"])
        let historyURL = try XCTUnwrap(URL(string: directAddress + "/rooms/ios-ack-loss/messages?afterSequence=0&upperSequence=1000&limit=1000"))
        var request = URLRequest(url: historyURL)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: request)
        let rows = try JSONDecoder().decode([ServerMessage].self, from: data)
        XCTAssertEqual(rows.filter { $0.clientMessageId == id }.count, 1)
    }
    func testUnboundSessionDoesNotEnqueueMessage() {
        let chat = ChatSession(room: "studio-session")
        chat.send("draft")
        XCTAssertTrue(chat.pending.isEmpty, "Unbound messages cannot be safely assigned to an account")
    }
    func testCancelledGenerationRejectsOldAckAndSubscription() throws {
        let chat = ChatSession(room: "studio-session")
        chat.connect(base: URL(string: "http://127.0.0.1:1")!, token: "test-token")
        XCTAssertTrue(chat.send("pending"))
        let id = try XCTUnwrap(chat.pending.first?.id)
        let old = chat.generation
        chat.suspend()
        let decoder = JSONDecoder()
        let subscribed = try decoder.decode(Envelope.self, from: Data("{\"type\":\"subscribed\",\"headSequence\":0}".utf8))
        XCTAssertFalse(chat.process(subscribed, generation: old))
        XCTAssertEqual(chat.status, "Disconnected")
        let message = ServerMessage(roomId: "studio-session", messageId: "server", clientMessageId: id, serverSequence: 1, text: "pending", isOwn: true, sentAt: "")
        let payload = try JSONSerialization.data(withJSONObject: ["type": "ack", "message": JSONSerialization.jsonObject(with: JSONEncoder().encode(message))])
        let ack = try decoder.decode(Envelope.self, from: payload)
        XCTAssertFalse(chat.process(ack, generation: old))
        XCTAssertEqual(chat.pending.first?.id, id)
        XCTAssertTrue(chat.messages.isEmpty)
        XCTAssertTrue(chat.process(ack, generation: chat.generation))
        XCTAssertTrue(chat.pending.isEmpty)
    }
    func testRetryPolicyResetsOnSubscriptionAndStopsAtLimit() {
        var policy = ChatReconnectPolicy()
        XCTAssertEqual(policy.failed(), 1)
        XCTAssertEqual(policy.failed(), 2)
        policy.subscribed()
        XCTAssertEqual(policy.failed(), 1)
        for _ in 0..<4 { XCTAssertNotNil(policy.failed()) }
        XCTAssertNil(policy.failed())
        XCTAssertEqual(policy.failures, policy.maximumFailures)
    }
    func testBoundPendingCannotSwitchAccountOrBeClearedByStop() throws {
        let chat = ChatSession(room: "studio-session")
        chat.connect(base: URL(string: "http://127.0.0.1:1")!, token: "first")
        XCTAssertTrue(chat.send("pending"))
        let id = try XCTUnwrap(chat.pending.first?.id)
        chat.connect(base: URL(string: "http://127.0.0.1:2")!, token: "second")
        XCTAssertEqual(chat.pending.first?.id, id)
        chat.stop()
        XCTAssertTrue(chat.hasServerSession)
        XCTAssertEqual(chat.pending.first?.id, id)
    }
    func testDelayedReceiveAfterSuspendIsIgnored() async throws {
        let chat = ChatSession(room: "studio-session")
        chat.connect(base: URL(string: "http://127.0.0.1:1")!, token: "first")
        XCTAssertTrue(chat.send("pending"))
        let id = try XCTUnwrap(chat.pending.first?.id)
        let message = ServerMessage(roomId: "studio-session", messageId: "server", clientMessageId: id, serverSequence: 1, text: "pending", isOwn: true, sentAt: "")
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(message))
        let data = try JSONSerialization.data(withJSONObject: ["type": "ack", "message": object])
        let packet = try JSONDecoder().decode(Envelope.self, from: data)
        let old = chat.generation
        var continuation: CheckedContinuation<Envelope, Never>?
        let task = Task { try await chat.receiveCurrent(generation: old) { await withCheckedContinuation { continuation = $0 } } }
        while continuation == nil { await Task.yield() }
        chat.suspend()
        continuation?.resume(returning: packet)
        let result = try await task.value
        XCTAssertNil(result)
        XCTAssertEqual(chat.pending.first?.id, id)
        XCTAssertTrue(chat.messages.isEmpty)
    }
    func testDelayedSendCompletionAfterSuspendDoesNotStartDeadline() async throws {
        let chat = ChatSession(room: "studio-session")
        chat.connect(base: URL(string: "http://127.0.0.1:1")!, token: "first")
        XCTAssertTrue(chat.send("pending"))
        let item = try XCTUnwrap(chat.pending.first)
        let old = chat.generation
        var continuation: CheckedContinuation<Void, Never>?
        let task = Task { try await chat.completeSend(item, generation: old, valid: { true }) { await withCheckedContinuation { continuation = $0 } } }
        while continuation == nil { await Task.yield() }
        chat.suspend()
        continuation?.resume()
        let completed = try await task.value
        XCTAssertFalse(completed)
        XCTAssertEqual(chat.deadlineCount, 0)
        XCTAssertEqual(chat.pending.first?.id, item.id)
    }
    func testPendingDiscardRequiresConfirmation() throws {
        let chat = ChatSession(room: "studio-session")
        chat.connect(base: URL(string: "http://127.0.0.1:1")!, token: "first")
        XCTAssertTrue(chat.send("pending"))
        let id = try XCTUnwrap(chat.pending.first?.id)
        chat.discard(id, confirmed: false)
        XCTAssertEqual(chat.pending.first?.id, id)
        chat.discard(id, confirmed: true)
        XCTAssertTrue(chat.pending.isEmpty)
    }
    func testDelayedSubscriptionAfterSuspendIsIgnored() async throws {
        let chat = ChatSession(room: "studio-session")
        chat.connect(base: URL(string: "http://127.0.0.1:1")!, token: "first")
        let packet = try JSONDecoder().decode(Envelope.self, from: Data("{\"type\":\"subscribed\",\"headSequence\":0}".utf8))
        let old = chat.generation
        var continuation: CheckedContinuation<Envelope, Never>?
        let task = Task { try await chat.receiveCurrent(generation: old) { await withCheckedContinuation { continuation = $0 } } }
        while continuation == nil { await Task.yield() }
        chat.suspend()
        continuation?.resume(returning: packet)
        let result = try await task.value
        XCTAssertNil(result)
        XCTAssertEqual(chat.status, "Disconnected")
    }
    func testSuspendedReconnectDoesNotChangeStatus() async throws {
        let chat = ChatSession(room: "studio-session")
        chat.connect(base: URL(string: "http://127.0.0.1:1")!, token: "first")
        try await Task.sleep(nanoseconds: 200_000_000)
        chat.suspend()
        let generation = chat.generation
        try await Task.sleep(nanoseconds: 1_300_000_000)
        XCTAssertEqual(chat.generation, generation)
        XCTAssertEqual(chat.status, "Disconnected")
    }
    private func fixtureURL() throws -> URL {
        guard let value = ProcessInfo.processInfo.environment["FANSTAGE_PHASE1B_FIXTURE"], let url = URL(string: value) else { throw XCTSkip("Loopback socket fixture not configured") }
        return url
    }
    private func fixtureCount(_ key: String, at base: URL) async throws -> Int {
        let (data, _) = try await URLSession.shared.data(from: base.appendingPathComponent("stats"))
        return (try JSONDecoder().decode([String: Int].self, from: data))[key] ?? 0
    }
    private func waitForCount(_ key: String, _ count: Int, at base: URL) async throws {
        for _ in 0..<200 {
            if try await fixtureCount(key, at: base) >= count { return }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTFail("Fixture did not observe expected socket count for \(key)")
    }
    func testRealSocketRetryLimitAndResetWhenConfigured() async throws {
        let base = try fixtureURL()
        let fast: (Int) async throws -> Void = { _ in try await Task.sleep(nanoseconds: 20_000_000) }
        let limit = ChatSession(room: "limit", retrySleep: fast)
        limit.connect(base: base, token: "fixture")
        try await waitForCount("limit", 6, at: base)
        for _ in 0..<100 where limit.status != "Disconnected" { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(limit.status, "Disconnected")
        let limitCount = try await fixtureCount("limit", at: base)
        XCTAssertEqual(limitCount, 6)
        limit.stop()
        let reset = ChatSession(room: "reset", retrySleep: fast)
        reset.connect(base: base, token: "fixture")
        try await waitForCount("reset", 6, at: base)
        for _ in 0..<100 where reset.status != "Connected" { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(reset.status, "Connected")
        _ = try await URLSession.shared.data(from: base.appendingPathComponent("release/reset"))
        try await waitForCount("reset", 11, at: base)
        for _ in 0..<100 where reset.status != "Connected" { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(reset.status, "Connected")
        let resetCount = try await fixtureCount("reset", at: base)
        XCTAssertEqual(resetCount, 11)
        reset.stop()
    }
    func testRealSocketSuspendStopsRetryWhenConfigured() async throws {
        let base = try fixtureURL()
        let sleep: (Int) async throws -> Void = { _ in try await Task.sleep(nanoseconds: 2_000_000_000) }
        let suspended = ChatSession(room: "cancel", retrySleep: sleep)
        let stopped = ChatSession(room: "cancelstop", retrySleep: sleep)
        suspended.connect(base: base, token: "fixture")
        stopped.connect(base: base, token: "fixture")
        try await waitForCount("cancel", 1, at: base)
        try await waitForCount("cancelstop", 1, at: base)
        suspended.suspend(); stopped.stop()
        try await Task.sleep(nanoseconds: 2_200_000_000)
        let suspendedCount = try await fixtureCount("cancel", at: base)
        let stoppedCount = try await fixtureCount("cancelstop", at: base)
        XCTAssertEqual(suspendedCount, 1)
        XCTAssertEqual(stoppedCount, 1)
        XCTAssertEqual(suspended.status, "Disconnected")
        XCTAssertEqual(stopped.status, "Disconnected")
        suspended.stop()
    }
    func testDelayedRealSocketDoesNotCorruptNewSessionWhenConfigured() async throws {
        let base = try fixtureURL()
        let chat = ChatSession(room: "delayed")
        chat.connect(base: base, token: "fixture")
        try await waitForCount("delayed_held", 1, at: base)
        let old = chat.generation
        chat.suspend()
        chat.reconnect()
        try await waitForCount("delayed", 2, at: base)
        for _ in 0..<100 where chat.status != "Connected" { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(chat.status, "Connected")
        let current = chat.generation
        XCTAssertNotEqual(old, current)
        _ = try await URLSession.shared.data(from: base.appendingPathComponent("release/delayed"))
        try await waitForCount("delayed_release_attempted", 1, at: base)
        XCTAssertEqual(chat.generation, current)
        XCTAssertEqual(chat.status, "Connected")
        XCTAssertTrue(chat.messages.isEmpty)
        XCTAssertTrue(chat.pending.isEmpty)
        XCTAssertEqual(chat.deadlineCount, 0)
        chat.stop()
    }
    func testTimelineMergesLateBackfillWithoutLosingNewEvents() {
        var timeline = ChatTimeline(room: "room")
        func row(_ n: Int, _ room: String = "room") -> ServerMessage {
            ServerMessage(roomId: room, messageId: "\(n)", clientMessageId: nil, serverSequence: n, text: "\(n)", isOwn: false, sentAt: "")
        }
        timeline.merge(row(1)); timeline.merge(row(3)); timeline.merge(row(4))
        XCTAssertTrue(timeline.hasGap)
        timeline.merge(row(2)); timeline.merge(row(2)); timeline.merge(row(5, "other"))
        XCTAssertEqual(timeline.messages.map(\.serverSequence), [1, 2, 3, 4])
        XCTAssertEqual(timeline.cursor, 4)
        XCTAssertFalse(timeline.hasGap)
    }
    func testFakeTransportLateBackfillMergesNewerEvent() async throws {
        let transport = FakeChatTransport()
        let chat = ChatSession(room: "room", transport: transport)
        chat.connect(base: URL(string: "http://localhost")!, token: "fixture")
        for _ in 0..<1000 where transport.connections.isEmpty { await Task.yield() }
        let connection = try XCTUnwrap(transport.connections.first)
        func event(_ n: Int) -> Envelope {
            Envelope(type: "message", headSequence: nil, message: ServerMessage(roomId: "room", messageId: "\(n)", clientMessageId: nil, serverSequence: n, text: "\(n)", isOwn: false, sentAt: ""), clientMessageId: nil, code: nil)
        }
        connection.deliver(Envelope(type: "subscribed", headSequence: 0, message: nil, clientMessageId: nil, code: nil))
        connection.deliver(event(1)); connection.deliver(event(3))
        for _ in 0..<1000 where transport.fetchWaiting == nil { await Task.yield() }
        XCTAssertNotNil(transport.fetchWaiting)
        let recovery = try XCTUnwrap(chat.recoveryTaskForTesting)
        connection.deliver(event(4))
        for _ in 0..<1000 where !chat.messages.contains(where: { $0.serverSequence == 4 }) { await Task.yield() }
        let backfill = try XCTUnwrap(event(2).message)
        transport.completeFetch([backfill])
        await recovery.value
        XCTAssertEqual(chat.messages.map(\.serverSequence), [1, 2, 3, 4])
        XCTAssertFalse(chat.gapUnresolved)
        chat.suspend()
        connection.deliver(event(5))
    }
    func testFakeTransportIgnoresOldConnectionEvent() async throws {
        let transport = FakeChatTransport()
        let chat = ChatSession(room: "room", transport: transport)
        chat.connect(base: URL(string: "http://localhost")!, token: "fixture")
        for _ in 0..<1000 where transport.connections.isEmpty { await Task.yield() }
        let old = try XCTUnwrap(transport.connections.first)
        chat.suspend(); chat.reconnect()
        for _ in 0..<1000 where transport.connections.count < 2 { await Task.yield() }
        XCTAssertTrue(old.closed)
        old.deliver(Envelope(type: "subscribed", headSequence: 9, message: nil, clientMessageId: nil, code: nil))
        let current = try XCTUnwrap(transport.connections.last)
        current.deliver(Envelope(type: "subscribed", headSequence: 0, message: nil, clientMessageId: nil, code: nil))
        for _ in 0..<1000 where chat.status != "Connected" { await Task.yield() }
        XCTAssertEqual(chat.status, "Connected")
        XCTAssertTrue(chat.messages.isEmpty)
        XCTAssertFalse(chat.gapUnresolved)
        XCTAssertTrue(transport.fetchedRanges.isEmpty)
        chat.suspend()
        current.deliver(Envelope(type: "subscribed", headSequence: 0, message: nil, clientMessageId: nil, code: nil))
    }
    func testFakeTransportCancelledLateHTTPDoesNotAlterNewSession() async throws {
        let transport = FakeChatTransport()
        let chat = ChatSession(room: "room", transport: transport)
        let base = URL(string: "http://localhost")!
        chat.connect(base: base, token: "fixture")
        for _ in 0..<1000 where transport.connections.isEmpty { await Task.yield() }
        let old = try XCTUnwrap(transport.connections.first)
        func event(_ n: Int) -> Envelope { Envelope(type: "message", headSequence: nil, message: ServerMessage(roomId: "room", messageId: "\(n)", clientMessageId: nil, serverSequence: n, text: "\(n)", isOwn: false, sentAt: ""), clientMessageId: nil, code: nil) }
        old.deliver(Envelope(type: "subscribed", headSequence: 0, message: nil, clientMessageId: nil, code: nil))
        old.deliver(event(2))
        for _ in 0..<1000 where transport.fetchWaiting == nil { await Task.yield() }
        XCTAssertNotNil(transport.fetchWaiting)
        let previousRecovery = try XCTUnwrap(chat.recoveryTaskForTesting)
        chat.connect(base: base, token: "new-fixture")
        for _ in 0..<1000 where transport.connections.count < 2 { await Task.yield() }
        let current = try XCTUnwrap(transport.connections.last)
        current.deliver(Envelope(type: "subscribed", headSequence: 0, message: nil, clientMessageId: nil, code: nil))
        current.deliver(event(1))
        for _ in 0..<1000 where chat.messages.isEmpty { await Task.yield() }
        transport.completeFetch([try XCTUnwrap(event(2).message)])
        await previousRecovery.value
        XCTAssertEqual(chat.messages.map(\.serverSequence), [1])
        XCTAssertFalse(chat.gapUnresolved)
        chat.suspend(); old.deliver(event(3)); current.deliver(event(3))
    }
    func testFakeTransportLateSendCompletionDoesNotRestartDeadline() async throws {
        let transport = FakeChatTransport()
        let chat = ChatSession(room: "room", transport: transport)
        chat.connect(base: URL(string: "http://localhost")!, token: "fixture")
        for _ in 0..<1000 where transport.connections.isEmpty { await Task.yield() }
        let connection = try XCTUnwrap(transport.connections.first)
        connection.holdSend = true
        connection.deliver(Envelope(type: "subscribed", headSequence: 0, message: nil, clientMessageId: nil, code: nil))
        for _ in 0..<1000 where chat.status != "Connected" { await Task.yield() }
        XCTAssertTrue(chat.send("hello"))
        for _ in 0..<1000 where connection.sendWaiting == nil { await Task.yield() }
        XCTAssertNotNil(connection.sendWaiting)
        let id = try XCTUnwrap(chat.pending.first?.id)
        chat.suspend(); connection.completeSend()
        for _ in 0..<50 { await Task.yield() }
        XCTAssertEqual(chat.deadlineCount, 0)
        XCTAssertEqual(chat.pending.first?.id, id)
        connection.deliver(Envelope(type: "subscribed", headSequence: 0, message: nil, clientMessageId: nil, code: nil))
    }
    func testFakeTransportFailureAndCancellationDoNotOpenAnotherSocket() async throws {
        let transport = FakeChatTransport()
        let chat = ChatSession(room: "room", transport: transport, retrySleep: { _ in try await Task.sleep(nanoseconds: 60_000_000_000) })
        chat.connect(base: URL(string: "http://localhost")!, token: "fixture")
        for _ in 0..<1000 where transport.connections.isEmpty { await Task.yield() }
        let connection = try XCTUnwrap(transport.connections.first)
        connection.deliver(Envelope(type: "subscribed", headSequence: 0, message: nil, clientMessageId: nil, code: nil))
        for _ in 0..<1000 where chat.status != "Connected" { await Task.yield() }
        XCTAssertEqual(chat.status, "Connected")
        connection.failReceive(URLError(.networkConnectionLost))
        for _ in 0..<1000 where chat.status != "Reconnecting" { await Task.yield() }
        XCTAssertEqual(chat.status, "Reconnecting")
        chat.suspend()
        for _ in 0..<100 { await Task.yield() }
        XCTAssertEqual(transport.connections.count, 1)
        XCTAssertEqual(chat.status, "Disconnected")
    }
    func testRealHTTPDelayedResponseCannotAlterNewSessionWhenConfigured() async throws {
        let base = try fixtureURL()
        let chat = ChatSession(room: "httpdelay")
        chat.connect(base: base, token: "fixture")
        try await waitForCount("http_held", 1, at: base)
        let oldRecovery = try XCTUnwrap(chat.recoveryTaskForTesting)
        chat.connect(base: base, token: "fixture")
        try await waitForCount("httpdelay", 2, at: base)
        for _ in 0..<200 where !chat.messages.contains(where: { $0.text == "current" }) { try await Task.sleep(nanoseconds: 25_000_000) }
        XCTAssertEqual(chat.messages.map(\.text), ["current"])
        _ = try await URLSession.shared.data(from: base.appendingPathComponent("release/http"))
        await oldRecovery.value
        for _ in 0..<200 {
            if try await fixtureCount("http_release_attempted", at: base) + fixtureCount("http_write_failed", at: base) > 0 { break }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        let attempted = try await fixtureCount("http_release_attempted", at: base)
        let failed = try await fixtureCount("http_write_failed", at: base)
        XCTAssertEqual(attempted + failed, 1)
        XCTAssertEqual(chat.messages.map(\.text), ["current"])
        XCTAssertFalse(chat.gapUnresolved)
        chat.stop()
    }
    func testConversationReadStateIsScopedPerArtist() {
        let store = FanStore()
        let artist = Artist.all[0]
        XCTAssertTrue(store.unreadArtists.contains(artist.id))
        store.markRead(artist)
        XCTAssertFalse(store.unreadArtists.contains(artist.id))
        XCTAssertTrue(store.unreadArtists.contains(Artist.all[1].id))
    }
    func testLocalSocketLifecycleObservationWhenConfigured() async throws {
        guard ProcessInfo.processInfo.environment["FANSTAGE_PHASE3_OBSERVE"] == "1" else { throw XCTSkip("Lifecycle observation not configured") }
        let base = try fixtureURL()
        let chat = ChatSession(room: "soak")
        func residentBytes() -> UInt64 {
            var info = mach_task_basic_info()
            var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
            let result = withUnsafeMutablePointer(to: &info) { ptr in
                ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) }
            }
            return result == KERN_SUCCESS ? info.resident_size : 0
        }
        let started = Date()
        let initial = residentBytes()
        var peak = initial
        var cycles = 0
        while Date().timeIntervalSince(started) < 120 {
            chat.connect(base: base, token: "fixture")
            for _ in 0..<100 where chat.status != "Connected" { try await Task.sleep(nanoseconds: 20_000_000) }
            XCTAssertEqual(chat.status, "Connected")
            chat.suspend()
            cycles += 1
            peak = max(peak, residentBytes())
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        chat.stop()
        print("PHASE3_LIFECYCLE duration=\(Int(Date().timeIntervalSince(started))) cycles=\(cycles) initial_bytes=\(initial) final_bytes=\(residentBytes()) peak_bytes=\(peak)")
    }
    func testReplacingFailedPlaybackDoesNotSurfaceStaleError() async throws {
        let session = PlaybackSession()
        let video = try XCTUnwrap(Bundle.main.url(forResource: "demo", withExtension: "mp4"))
        session.load(try XCTUnwrap(URL(string: "http://127.0.0.1:1/missing.mp4")))
        session.load(video)
        for _ in 0..<100 where session.player.currentItem?.status != .readyToPlay { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(session.player.currentItem?.status, .readyToPlay)
        XCTAssertNil(session.error)
        session.stop()
        XCTAssertFalse(session.isBuffering)
    }
    func testCatalogLoaderFailureAndRetry() async {
        var attempts = 0
        let loader = CatalogLoader {
            attempts += 1
            if attempts == 1 { throw URLError(.cannotLoadFromNetwork) }
            return Artist.all
        }
        await loader.load()
        XCTAssertEqual(loader.state, .failed)
        await loader.load()
        XCTAssertEqual(loader.state, .ready(Artist.all))
    }
    func testCatalogLoaderIgnoresCancelledResult() async {
        var continuation: CheckedContinuation<[Artist], Never>?
        let loader = CatalogLoader { await withCheckedContinuation { continuation = $0 } }
        let task = Task { await loader.load() }
        while continuation == nil { await Task.yield() }
        task.cancel()
        continuation?.resume(returning: Artist.all)
        await task.value
        XCTAssertEqual(loader.state, .loading)
    }
    func testLiveRoomsMapToExistingLocalDemoVideos() {
        XCTAssertEqual(DemoMedia.url(for: "studio-session")?.path, "/demo-media/demo-01.mp4")
        XCTAssertEqual(DemoMedia.url(for: "sketch-break")?.path, "/demo-media/demo-02.mp4")
        XCTAssertEqual(DemoMedia.url(for: "tabletop-night")?.path, "/demo-media/demo-03.mp4")
        XCTAssertNil(DemoMedia.url(for: "benchmark"))
    }
    func testCatalogLoaderIgnoresOlderCompletedRequest() async {
        var continuations: [CheckedContinuation<[Artist], Never>] = []
        let loader = CatalogLoader { await withCheckedContinuation { continuations.append($0) } }
        let first = Task { await loader.load() }
        while continuations.count < 1 { await Task.yield() }
        let second = Task { await loader.load() }
        while continuations.count < 2 { await Task.yield() }
        continuations[1].resume(returning: [Artist.all[1]])
        await second.value
        continuations[0].resume(returning: [Artist.all[0]])
        await first.value
        XCTAssertEqual(loader.state, .ready([Artist.all[1]]))
    }
}
