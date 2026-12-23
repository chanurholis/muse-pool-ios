import Foundation

/// Progress of one turn, in the order the UI shows it.
public enum TurnEvent: Equatable, Sendable {
    case connecting(UUID)
    case handoff(to: UUID, lines: Int)
    case failover(from: UUID, to: UUID, reason: String)
    case thinking(UUID)
    case draft(UUID, String)
    case reply(TurnReply)
    case idle(UUID, replied: Bool)
    case failed(UUID?, String)
}

/// What a turn changed about the pool, for the store to apply (state, cooldown, counters).
public struct AccountOutcome: Equatable, Sendable {
    public var accountId: UUID
    public var state: AccountState
    public var lastError: String?
    public var cooldownUntil: Date?
    public var turnDelta: Int
    public var errorDelta: Int
    public var vmId: String?
}

public struct TurnConfig: Sendable {
    public var connectTimeout: TimeInterval = 45
    public var sendTimeout: TimeInterval = 60
    public var firstReplyWait: TimeInterval = 300
    public var quietAfterReply: TimeInterval = 10
    public var pollInterval: TimeInterval = 1
    public var pollLimit = 20
    public var appName = "MusePool"

    public init() {}
}

/// Port of Muara's `muse_chat` turn flow: pick accounts, connect, find or create the thread's session,
/// hand over the transcript when the account changes, send, fail over only if nothing was sent, then read
/// history until the reply settles.
public actor TurnEngine {
    public let factory: MuseBackendFactory
    public var config: TurnConfig
    private let sleeper: Sleeper
    private var roundRobin = 0

    public init(factory: MuseBackendFactory, config: TurnConfig = TurnConfig(), sleeper: Sleeper = RealSleeper()) {
        self.factory = factory
        self.config = config
        self.sleeper = sleeper
    }

    public struct Result: Sendable {
        public var thread: PoolThread
        public var outcomes: [AccountOutcome]
        public var events: [TurnEvent]
        public var usedAccountId: UUID?
    }

    /// Runs one turn. `onEvent` is called as it progresses (on the actor); the final thread is returned.
    public func run(text: String, thread input: PoolThread, accounts: [Account], settings: PoolSettings,
                    now: @escaping @Sendable () -> Date = { Date() },
                    onEvent: @escaping @Sendable (TurnEvent) async -> Void = { _ in }) async -> Result {
        var thread = input
        var outcomes: [AccountOutcome] = []
        var events: [TurnEvent] = []
        func emit(_ e: TurnEvent) async { events.append(e); await onEvent(e) }

        let labels = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0.label) })
        let order = PoolRouter.order(accounts: accounts, mode: settings.mode, strategy: settings.strategy,
                                     activeId: settings.activeAccountId, roundRobin: roundRobin, now: now())
        if settings.mode == .merge && settings.strategy == .roundRobin { roundRobin += 1 }
        guard !order.isEmpty else {
            await emit(.failed(nil, "No account is available. Check the logins or wait for the cooldown to end."))
            return Result(thread: thread, outcomes: [], events: events, usedAccountId: nil)
        }

        let userMessage = ChatMessage(seq: 0, messageId: "local-\(UUID().uuidString.lowercased())", role: "user", text: text,
                                      atMs: Int64(now().timeIntervalSince1970 * 1000))
        var previous: UUID? = nil
        var previousReason: String? = nil

        for (index, accountId) in order.enumerated() {
            guard let account = accounts.first(where: { $0.id == accountId }) else { continue }
            if let prev = previous, let reason = previousReason {
                await emit(.failover(from: prev, to: accountId, reason: reason))
                thread.append(ChatMessage(seq: 0, messageId: "note-\(UUID().uuidString.lowercased())", role: "system",
                                          text: "Redirected from \(labels[prev] ?? "another account"): \(reason).",
                                          atMs: Int64(now().timeIntervalSince1970 * 1000), kind: "note"), now: now())
            }
            let backend = await factory.backend(for: account)
            await emit(.connecting(accountId))

            // 1. connect
            let identity: MuseIdentity
            do {
                identity = try await withTimeout(config.connectTimeout, sleeper: sleeper) { try await backend.connect() }
            } catch {
                let (outcome, reason) = failure(accountId, error, now: now())
                outcomes.append(outcome)
                previous = accountId
                previousReason = reason
                if index == order.count - 1 { await emit(.failed(accountId, reason)) }
                continue
            }

            // 2. find the thread on this account (open or create)
            var sessionId = thread.sessions[accountId]
            do {
                if let sid = sessionId {
                    do {
                        _ = try await backend.history(sessionId: sid, limit: 1, beforeSeq: nil)
                    } catch let e as GatewayError where e.isNotFound {
                        sessionId = nil
                    }
                }
                if sessionId == nil {
                    let sid = try await backend.startSession(title: ThreadStore.remoteTitle(thread.title, appName: config.appName))
                    sessionId = sid
                    thread.sessions[accountId] = sid
                }
            } catch {
                let (outcome, reason) = failure(accountId, error, now: now())
                outcomes.append(outcome)
                previous = accountId
                previousReason = reason
                if index == order.count - 1 { await emit(.failed(accountId, reason)) }
                continue
            }

            // 3. hand-over when another account answered before
            var outgoing = text
            if thread.needsHandoff(to: accountId) {
                let prior = thread.handoffPrior(for: accountId, labels: labels)
                if !prior.isEmpty {
                    outgoing = Handoff.compose(prior: prior, text: text, appName: config.appName)
                    await emit(.handoff(to: accountId, lines: prior.count))
                }
            }

            // 4. baseline, then send. From here on there is no fail-over: the message may have arrived.
            var baseline: Int64 = 0
            if let last = try? await backend.history(sessionId: sessionId, limit: 1, beforeSeq: nil).last { baseline = last.seq }
            do {
                let sid = sessionId
                let payload = outgoing
                try await withTimeout(config.sendTimeout, sleeper: sleeper) { try await backend.send(sessionId: sid, text: payload) }
            } catch {
                let (outcome, reason) = failure(accountId, error, now: now())
                outcomes.append(outcome)
                previous = accountId
                previousReason = reason
                if index == order.count - 1 { await emit(.failed(accountId, reason)) }
                continue
            }
            var sentMessage = userMessage
            sentMessage.accountId = accountId
            thread.append(sentMessage, now: now())
            thread.markSynced(accountId)
            thread.lastAccountId = accountId
            await emit(.thinking(accountId))

            // 5. read history until the reply settles
            var replied = false
            var drafts: [Int64: String] = [:]
            var seen = Set<Int64>()
            var deadline = now().addingTimeInterval(config.firstReplyWait)
            var lastError: String? = nil
            while now() < deadline {
                try? await sleeper.sleep(seconds: config.pollInterval)
                let page: [ChatMessage]
                do {
                    page = try await backend.history(sessionId: sessionId, limit: config.pollLimit, beforeSeq: nil)
                } catch {
                    lastError = (error as? GatewayError)?.message ?? "\(error)"
                    if let g = error as? GatewayError, case .auth = g { break }
                    continue
                }
                for var m in page where m.seq > baseline && m.role == "assistant" {
                    if m.final {
                        guard !seen.contains(m.seq) else { continue }
                        seen.insert(m.seq)
                        drafts[m.seq] = nil
                        m.accountId = accountId
                        m.accountLabel = account.label
                        thread.append(m, now: now())
                        thread.markSynced(accountId)
                        await emit(.reply(TurnReply(accountId: accountId, message: m)))
                        if m.isReply(after: baseline) {
                            replied = true
                            deadline = now().addingTimeInterval(config.quietAfterReply)
                        }
                    } else if drafts[m.seq] != m.text {
                        drafts[m.seq] = m.text
                        await emit(.draft(accountId, m.text))
                        deadline = max(deadline, now().addingTimeInterval(config.quietAfterReply))
                    }
                }
                if replied && drafts.isEmpty && now() >= deadline { break }
            }
            await emit(.idle(accountId, replied: replied))
            outcomes.append(AccountOutcome(accountId: accountId, state: .online,
                                           lastError: replied ? nil : (lastError ?? (replied ? nil : "No reply within \(Int(config.firstReplyWait / 60)) minutes")),
                                           cooldownUntil: nil, turnDelta: 1, errorDelta: replied ? 0 : 1,
                                           vmId: identity.vmId))
            return Result(thread: thread, outcomes: outcomes, events: events, usedAccountId: accountId)
        }
        return Result(thread: thread, outcomes: outcomes, events: events, usedAccountId: nil)
    }

    /// Cooldown + state for a pre-send failure (Muara rules).
    func failure(_ accountId: UUID, _ error: Error, now: Date) -> (AccountOutcome, String) {
        let kind = FailureKind(error)
        let secs = Cooldown.seconds(for: kind)
        let state: AccountState
        switch kind {
        case .auth: state = .authNeeded
        default: state = secs > 0 ? .cooldown : .error
        }
        let message = (error as? GatewayError)?.message ?? "\(error)"
        let outcome = AccountOutcome(accountId: accountId, state: state, lastError: Redaction.redact(message),
                                     cooldownUntil: secs > 0 ? now.addingTimeInterval(secs) : nil,
                                     turnDelta: 0, errorDelta: 1, vmId: nil)
        return (outcome, Cooldown.reason(for: kind))
    }
}

/// Races an operation against a timeout.
func withTimeout<T: Sendable>(_ seconds: TimeInterval, sleeper: Sleeper, _ op: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await op() }
        group.addTask {
            try await sleeper.sleep(seconds: seconds)
            throw GatewayError.timeout("timed out after \(Int(seconds))s")
        }
        let v = try await group.next()!
        group.cancelAll()
        return v
    }
}
