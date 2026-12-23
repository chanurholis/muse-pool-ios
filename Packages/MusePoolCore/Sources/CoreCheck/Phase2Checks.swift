import Foundation
import MusePoolCore

/// Phase 2 + 3 checks: Noise, protobuf, routes, auth chain, gateway session, client, models, handoff,
/// router/cooldown, thread store, turn engine. Interop with muse-cli's Python libs when available.
func runPhase2Checks() {
    let env = ProcessInfo.processInfo.environment
    let repo = env["MUSEPOOL_REPO"] ?? FileManager.default.currentDirectoryPath

    // MARK: Protobuf wire
    var w = ProtoWriter()
    w.uint64(1, 300)
    w.string(2, "hi")
    w.bool(5, true)
    check(hex(w.data) == "08ac021202686928 01".replacingOccurrences(of: " ", with: ""), "protobuf varint/string/bool encoding")
    let r = try! ProtoReader(w.data)
    check(r.varint(1) == 300 && r.string(2) == "hi" && r.bool(5) == true && r.bytes(9) == nil, "protobuf decoding")
    check((try? ProtoReader(Data([0x0a, 0x05, 0x01]))) == nil, "protobuf truncated bytes field rejected")
    var neg = ProtoWriter(); neg.int64(1, -2)
    check(neg.data.count == 11 && (try! ProtoReader(neg.data)).int64(1) == -2, "protobuf negative int64 is 10-byte varint")

    let req = ApplicationRequest(verb: "POST", path: "/chat/stream", headers: [HatchHeader(key: "x-request-id", value: "abc")],
                                 body: Data("{\"a\":1}".utf8), endBody: true)
    let frame = ServiceFrame(streamId: 7, kind: .request(req))
    let decodedFrame = try! ServiceFrame(decoding: frame.encode())
    check(decodedFrame == frame, "ServiceFrame request round trip")
    let resp = ServiceFrame(streamId: 7, kind: .response(ApplicationResponse(status: 503, headers: [], body: Data("x".utf8), endBody: false)))
    check(try! ServiceFrame(decoding: resp.encode()) == resp, "ServiceFrame response round trip")
    let rst = ServiceFrame(streamId: 9, kind: .reset(StreamReset(code: .refusedStream, reason: "busy")))
    check(try! ServiceFrame(decoding: rst.encode()) == rst, "ServiceFrame reset round trip")
    let chunk = ServiceFrame(streamId: 2, kind: .bodyChunk(BodyChunk(data: Data([1, 2, 3]), endBody: true)))
    check(try! ServiceFrame(decoding: chunk.encode()) == chunk, "ServiceFrame body_chunk round trip")
    let ntf = NoiseTransportFrame(chunkId: -5, chunkIndex: 0, totalChunks: 1, payload: Data([9]))
    check(try! NoiseTransportFrame(decoding: ntf.encode()) == ntf, "NoiseTransportFrame round trip (negative chunk id)")
    check(hex(ServiceRequest(service: .sentinel, payload: Data([1])).encode()) == "0801120101", "ServiceRequest sentinel encoding")
    check(ServiceRequest(service: .daemon, payload: Data([1])).encode().count == 3, "ServiceRequest daemon omits default enum")

    // MARK: Noise self-test
    do {
        var ini = NoiseXXHandshake(role: .initiator)
        var res = NoiseXXHandshake(role: .responder)
        let m1 = try ini.writeMessage()
        check(m1.count == 32, "XX message 1 = e + plaintext empty payload (no key yet)")
        _ = try res.readMessage(m1)
        let m2 = try res.writeMessage(payload: Data("srv".utf8))
        check(m2.count == 32 + 48 + 3 + 16, "XX message 2 = e + enc(s) + enc(payload)")
        let p2 = try ini.readMessage(m2)
        check(p2 == Data("srv".utf8), "responder payload decrypted")
        let m3 = try ini.writeMessage()
        check(m3.count == 48 + 16, "XX message 3 = enc(s) + enc(empty)")
        _ = try res.readMessage(m3)
        check(ini.isFinished && res.isFinished, "handshake finished on both sides")
        var ti = try ini.split()
        var tr = try res.split()
        check(ti.handshakeHash == tr.handshakeHash, "handshake hashes agree")
        let c = try ti.encrypt(Data("hello".utf8))
        let d1 = try tr.decrypt(c)
        check(d1 == Data("hello".utf8), "transport encrypt/decrypt initiator->responder")
        let c2 = try tr.encrypt(Data("balas".utf8))
        let d2 = try ti.decrypt(c2)
        check(d2 == Data("balas".utf8), "transport encrypt/decrypt responder->initiator")
        var tampered = Data(c)
        tampered[tampered.startIndex] ^= 0xff
        check((try? tr.decrypt(tampered)) == nil, "tampered ciphertext rejected")
        check((try? ti.encrypt(Data(count: 70_000))) == nil, "oversized Noise message rejected")
        var wrongTurn = NoiseXXHandshake(role: .responder)
        check((try? wrongTurn.writeMessage()) == nil, "responder cannot write first")
    } catch {
        check(false, "noise self-test threw \(error)")
    }

    // MARK: Noise interop with muse-cli's python `noise`
    if let peer = PythonPeer(script: "noise_peer.py", args: ["responder"]) {
        do {
            var ini = NoiseXXHandshake(role: .initiator)
            peer.write(try ini.writeMessage())
            guard let m2 = peer.read() else { throw GatewayError.closed("no m2") }
            _ = try ini.readMessage(m2)
            peer.write(try ini.writeMessage())
            var t = try ini.split()
            let pyHash = peer.read()
            check(pyHash == t.handshakeHash, "interop: handshake hash matches python noise (swift initiator)")
            peer.write(try t.encrypt(Data("from swift".utf8)))
            let echo = peer.read().map { try? t.decrypt($0) } ?? nil
            check(echo == Data("echo:from swift".utf8), "interop: python decrypts swift transport message and swift decrypts the echo")
            peer.write(try t.encrypt(Data("kedua".utf8)))
            let echo2 = peer.read().map { try? t.decrypt($0) } ?? nil
            check(echo2 == Data("echo:kedua".utf8), "interop: nonce counters stay in step")
            peer.write(try t.encrypt(Data()))
            let (code, err) = peer.finish()
            check(code == 0, "interop: python peer exited cleanly \(err.prefix(200))")
        } catch {
            check(false, "interop initiator threw \(error) \(peer.finish().1.prefix(300))")
        }
    } else {
        print("skip: python noise peer not available (set MUSEPOOL_PYTHON)")
    }
    if let peer = PythonPeer(script: "noise_peer.py", args: ["initiator"]) {
        do {
            var res = NoiseXXHandshake(role: .responder)
            guard let m1 = peer.read() else { throw GatewayError.closed("no m1") }
            _ = try res.readMessage(m1)
            peer.write(try res.writeMessage())
            guard let m3 = peer.read() else { throw GatewayError.closed("no m3") }
            _ = try res.readMessage(m3)
            var t = try res.split()
            check(peer.read() == t.handshakeHash, "interop: handshake hash matches (swift responder)")
            peer.write(try t.encrypt(Data("r".utf8)))
            check(peer.read().map { try? t.decrypt($0) } ?? nil == Data("echo:r".utf8), "interop: swift responder transport")
            peer.write(try t.encrypt(Data()))
            check(peer.finish().0 == 0, "interop: python initiator exited cleanly")
        } catch {
            check(false, "interop responder threw \(error)")
        }
    }

    // MARK: Protobuf interop with the real descriptors
    let pkg = env["MUSE_CLI_PKG"] ?? ""
    if FileManager.default.fileExists(atPath: "\(pkg)/desc0.bin") {
        let appReq = try! GatewaySession.buildRequest(route: GatewayRoute(method: "egress.approval.decide", http: "POST", path: "/approvals/{approval_id}/decide", service: "sentinel"),
                                                      pathParams: ["approval_id": "ap/1 x"], body: Data("{\"decision\":\"deny\"}".utf8), query: [], requestId: "rid-1")
        let sf = ServiceFrame(streamId: 42, kind: .request(appReq))
        let env1 = NoiseTransportFrame(chunkId: 123456789, chunkIndex: 0, totalChunks: 1,
                                       payload: ServiceRequest(service: .sentinel, payload: sf.encode()).encode()).encode()
        if let (code, out, err) = PythonPeer.runOnce(script: "proto_check.py", args: ["decode", hex(env1)], env: ["MUSE_CLI_PKG": pkg]) {
            check(code == 0, "interop: python parsed swift envelope \(err.prefix(200))")
            let d = (try? JSONSerialization.jsonObject(with: Data(out.utf8))) as? [String: Any] ?? [:]
            check((d["chunk_id"] as? NSNumber)?.int64Value == 123456789 && (d["has_total"] as? Bool) == true && (d["has_chunk_index"] as? Bool) == true, "interop: NoiseTransportFrame fields present as python sets them")
            check((d["service"] as? NSNumber)?.intValue == 1 && (d["stream_id"] as? NSNumber)?.int64Value == 42 && (d["kind"] as? String) == "request", "interop: ServiceRequest/ServiceFrame fields")
            check((d["verb"] as? String) == "POST" && (d["path"] as? String) == "/approvals/ap%2F1%20x/decide", "interop: path param quoting like urllib.parse.quote")
            let headers = (d["headers"] as? [[String]]) ?? []
            check(headers == [["x-request-id", "rid-1"], ["content-type", "application/json"]], "interop: request headers in muse-cli order")
            check((d["body"] as? String) == "{\"decision\":\"deny\"}" && (d["end_body"] as? Bool) == true, "interop: body + end_body")
        }
        if let (code, out, err) = PythonPeer.runOnce(script: "proto_check.py", args: ["encode"], env: ["MUSE_CLI_PKG": pkg]) {
            check(code == 0, "interop: python encoded fixtures \(err.prefix(200))")
            let d = (try? JSONSerialization.jsonObject(with: Data(out.utf8))) as? [String: Any] ?? [:]
            func frame(_ key: String) -> ServiceFrame? {
                guard let h = d[key] as? String else { return nil }
                let ntf = try? NoiseTransportFrame(decoding: unhex(h))
                guard let payload = ntf?.payload, let sr = try? ServiceResponse(decoding: payload) else { return nil }
                return try? ServiceFrame(decoding: sr.payload)
            }
            if case .response(let r)? = frame("response")?.kind {
                check(r.status == 200 && r.headers == [HatchHeader(key: "Content-Type", value: "application/json")] && r.endBody && String(decoding: r.body, as: UTF8.self).contains("sessions"), "interop: python response frame decoded")
            } else { check(false, "interop: response frame kind") }
            if case .response(let r)? = frame("head")?.kind { check(r.status == 500 && !r.endBody, "interop: head frame 500 without end_body") } else { check(false, "interop: head frame") }
            if case .bodyChunk(let b)? = frame("chunk")?.kind { check(b.data == Data("boom".utf8) && b.endBody, "interop: body_chunk frame") } else { check(false, "interop: chunk frame") }
            if case .reset(let x)? = frame("reset")?.kind { check(x.code == .refusedStream && x.reason == "refused", "interop: reset frame") } else { check(false, "interop: reset frame") }
            // Multi-chunk reassembly through a GatewaySession fed directly.
            let parts = (d["big_parts"] as? [String]) ?? []
            check(parts.count == 3, "interop: python split a 150 KB reply into 3 chunks")
            runAsync {
                let (client, server) = PipeSocket.pair()
                let gw = FakeGateway(socket: server)
                Task { await gw.run() }
                do {
                    let session = try await GatewaySession.handshake(vmId: "vm", socket: client)
                    // Open a stream so stream id 6 has a subscriber: ids start at 1, so open six.
                    var streams: [(Int64, AsyncStream<StreamEvent>)] = []
                    let silent = GatewayRoute(method: "x", http: "GET", path: "/silent")
                    await gw.silence("/silent")
                    for _ in 0..<6 { streams.append(try await session.open(route: silent)) }
                    check(streams.last?.0 == 6, "stream ids count from 1")
                    // Feed python's chunks as if they came off the wire, encrypted by the server transport.
                    for p in parts { try await gw.sendRaw(unhex(p)) }
                    var got: StreamEvent? = nil
                    for await ev in streams[5].1 { got = ev; break }
                    if case .response(let s, _, let body, let end)? = got?.kind {
                        check(s == 200 && body.count == 150_000 && end, "interop: 3-chunk NoiseTransportFrame reassembled into one 150 KB response")
                    } else { check(false, "interop: reassembled frame missing") }
                    await session.close()
                } catch { check(false, "chunk reassembly threw \(error)") }
            }
        }
    } else {
        print("skip: muse-cli descriptors not found (set MUSE_CLI_PKG)")
    }

    // MARK: Routes
    let routesURL = URL(fileURLWithPath: "\(repo)/MusePool/Resources/routes.json")
    let routes = try! GatewayRoutes(data: try! Data(contentsOf: routesURL))
    check(routes.routes.count > 400, "routes.json loaded (\(routes.routes.count) methods)")
    check(routes["chat.stream"]?.isSubscription == true && routes["chat.stream"]?.http == "POST", "chat.stream is a subscription POST")
    check(routes["egress.approvals"]?.hatchService == .sentinel && routes["identity"]?.hatchService == .daemon, "service mapping")
    check(routes["chat.subscribe"]?.requestTimeoutMs == 30000, "route timeouts parsed")
    check(try! GatewayRoutes.buildPath("/a/{id}", pathParams: ["id": "x y/z"]) == "/a/x%20y%2Fz", "path param percent-encoding")
    check(try! GatewayRoutes.buildPath("/f/{*path}", pathParams: ["path": "/dir/a b.txt"]) == "/f/dir/a%20b.txt", "wildcard param keeps slashes, strips leading slash")
    check(try! GatewayRoutes.buildPath("/h", query: [("limit", "40"), ("session_id", "s 1"), ("skip", nil)]) == "/h?limit=40&session_id=s+1", "query string with urlencode semantics")
    check(try! GatewayRoutes.buildPath("/h?x=1", query: [("y", "2")]) == "/h?x=1&y=2", "query appends with &")
    do { _ = try GatewayRoutes.buildPath("/a/{id}"); check(false, "missing param should throw") } catch { check(error as? RouteError == .missingPathParameters(["id"]), "missing path param reported") }
    do { _ = try routes.route("nope"); check(false, "unknown route should throw") } catch { check(error as? RouteError == .unknownMethod("nope"), "unknown route reported") }

    // MARK: HatchAuth
    let cookie = "hatch_sess=abc; datr=x"
    let hreq = HatchAuth.hatchTokenRequest(cookie: cookie, accessToken: "tok", vmId: "vm1")
    check(hreq.httpMethod == "POST" && hreq.value(forHTTPHeaderField: "Authorization") == "Bearer tok" && hreq.value(forHTTPHeaderField: "Cookie") == cookie && hreq.value(forHTTPHeaderField: "Origin") == "https://muse.ai", "hatch token request headers")
    let hbody = (try? JSONSerialization.jsonObject(with: hreq.httpBody ?? Data())) as? [String: Any] ?? [:]
    check(hbody["vmAddress"] as? String == "wss://vm1.metaaivm.com/" && hbody["vmName"] as? String == "vm1", "hatch token body")
    check(HatchAuth.accessTokenRequest(cookie: cookie).httpBody == Data() && HatchAuth.sessionInfoRequest(cookie: cookie).httpMethod == "GET", "auth/check empty POST, session GET")
    let gurl = HatchAuth.gatewayURL(vmId: "vm1", hatchToken: "a/b+c=d e")
    check(gurl.absoluteString == "wss://hatch.metaaivm.com/v1/noise?vm_id=vm1&auth_token=a%2Fb%2Bc%3Dd%20e&app_id=hatch-web", "gateway URL quoting")
    runAsync {
        let http = FakeHTTP(["/api/session": (200, "{\"vm_id\":\"vm9\"}"), "/api/auth/check": (200, "{\"access_token\":\"AT\"}"),
                             "/api/hatch/token": (200, "{\"token\":\"HT\"}")])
        do {
            let t = try await HatchAuth.connectTokens(cookie: cookie, transport: http)
            check(t.vmId == "vm9" && t.accessToken == "AT" && t.hatchToken == "HT", "token chain: session -> auth/check -> hatch/token")
            let paths = http.seenRequests.map { $0.url!.path }
            check(paths == ["/api/session", "/api/auth/check", "/api/hatch/token"], "token chain order")
            check(http.seenRequests[2].value(forHTTPHeaderField: "Authorization") == "Bearer AT", "hatch/token carries bearer")
            let t2 = try await HatchAuth.connectTokens(cookie: cookie, knownVmId: "vmK", transport: http)
            check(t2.vmId == "vmK" && http.seenRequests.count == 5, "known vm id skips session lookup")
        } catch { check(false, "token chain threw \(error)") }
        let noVm = FakeHTTP(["/api/session": (200, "{\"status\":\"sleeping\"}")])
        do { _ = try await HatchAuth.fetchVmId(cookie: cookie, transport: noVm); check(false, "no vm id should throw") }
        catch { if case GatewayError.vmUnavailable? = error as? GatewayError { check(true, "missing vm_id -> vmUnavailable") } else { check(false, "missing vm_id error kind \(error)") } }
        let expired = FakeHTTP(["/api/auth/check": (401, "nope")])
        do { _ = try await HatchAuth.fetchAccessToken(cookie: cookie, transport: expired); check(false, "401 should throw") }
        catch { check((error as? GatewayError)?.kind == "auth", "401 on auth/check -> auth error") }
        do { _ = try await HatchAuth.connectTokens(cookie: "  ", transport: expired); check(false, "empty cookie should throw") }
        catch { check((error as? GatewayError)?.kind == "auth", "empty cookie -> auth error") }
        check(!HatchTokens(vmId: "v", accessToken: "a", hatchToken: "h", fetchedAt: Date(timeIntervalSinceNow: -1000)).isFresh(), "tokens expire after 15 min")
    }

    // MARK: GatewaySession over the fake gateway
    runAsync {
        let (client, server) = PipeSocket.pair()
        let gw = FakeGateway(socket: server)
        Task { await gw.run() }
        do {
            let session = try await GatewaySession.handshake(vmId: "vm", socket: client)
            let ident = try await session.callJSON(route: routes.route("identity"))
            check(((ident as? [String: Any])?["display_name"] as? String) == "Fake User", "callJSON unwraps result")
            let seen = await gw.seen
            check(seen.first?.request.verb == "GET" && seen.first?.request.path == "/identity" && seen.first?.service == .daemon, "request reached gateway as GET /identity")
            check(seen.first?.request.headers.first?.key == "x-request-id" && seen.first?.request.headers.count == 1, "GET without body has only x-request-id")
            // GET with body dict -> query (chat.history)
            _ = try await session.callJSON(route: routes.route("chat.history"), body: ["limit": 5, "session_id": "main"])
            let hist = await gw.seen.last!
            check(hist.request.path == "/chat/history?limit=5&session_id=main" && hist.request.body.isEmpty, "GET body merged into query")
            // POST body
            let started = try await session.callJSON(route: routes.route("session.start"), body: ["method": "/api/session/start", "params": ["origin": "fresh"]])
            check(((started as? [String: Any])?["session_id"] as? String) == "s1", "POST session.start")
            let post = await gw.seen.last!
            check(post.request.headers.map { $0.key } == ["x-request-id", "content-type"], "POST carries content-type")
            // Chunked body across response + body_chunk frames
            await gw.setChunkBodies(true)
            let list = try await session.callJSON(route: routes.route("sessions.list"))
            check((((list as? [String: Any])?["sessions"] as? [Any])?.count) == 2, "response split across body_chunk frames is joined")
            await gw.setChunkBodies(false)
            // 404 -> notFound
            do { _ = try await session.callJSON(route: routes.route("chat.history"), body: ["session_id": "ghost"]); check(false, "404 should throw") }
            catch { check((error as? GatewayError)?.isNotFound == true, "404 -> notFound") }
            // Sentinel service id
            _ = try await session.callJSON(route: routes.route("egress.approvals"), body: [:])
            let lastService = await gw.seen.last?.service
            check(lastService == .sentinel, "sentinel route carries service id 1")
            // Timeout
            await gw.silence("/chat/unread-count")
            do { _ = try await session.callJSON(route: routes.route("chat.unread_count"), timeout: 0.2); check(false, "timeout should throw") }
            catch { check((error as? GatewayError)?.kind == "timeout", "silent route times out") }
            // Concurrent calls on one connection
            async let a = session.callJSON(route: routes.route("identity"))
            async let b = session.callJSON(route: routes.route("sessions.list"))
            let (ra, rb) = try await (a, b)
            check((ra as? [String: Any])?["display_name"] != nil && (rb as? [String: Any])?["sessions"] != nil, "two concurrent calls are routed by stream id")
            let n = await session.framesIn
            check(n >= 7, "frames counted (\(n))")
            await session.close()
            let closedNow = await session.isClosed
            check(closedNow, "session closed")
            do { _ = try await session.callJSON(route: routes.route("identity")); check(false, "closed session should throw") }
            catch { check((error as? GatewayError)?.kind == "closed", "call after close -> closed") }
        } catch { check(false, "gateway session test threw \(error)") }
    }

    // MARK: MuseGatewayClient (connect retry, calls)
    runAsync {
        let http = FakeHTTP(["/api/session": (200, "{\"vm_id\":\"vm9\"}"), "/api/auth/check": (200, "{\"access_token\":\"AT\"}"),
                             "/api/hatch/token": (200, "{\"token\":\"HT\"}"), "/api/hatch/vm/wake": (200, "{}")])
        let dialer = FakeDialer([.status(503), .status(502), .connect])
        let acc = UUID()
        let client = MuseGatewayClient(accountId: acc, nodeId: "node1", routes: routes, cookies: FixedCookies(header: cookie),
                                       http: http, dialer: dialer, sleeper: FastSleeper())
        do {
            let ident = try await client.connect()
            check(ident.vmId == "vm9" && ident.displayName == "Fake User", "client connect returns identity")
            check(dialer.urls.count == 3 && dialer.urls[0].host == "hatch.metaaivm.com", "503/502 retried then connected")
            check(http.seenRequests.contains { $0.url!.path == "/api/hatch/vm/wake" }, "VM woken once on retry")
            check(http.seenRequests.filter { $0.url!.path == "/api/hatch/vm/wake" }.count == 1, "wake called exactly once")
            let sessions = try await client.listSessions(includeArchived: false)
            check(sessions.count == 1 && sessions[0].sessionId == nil && sessions[0].title == "Today's topic", "listSessions maps main chat")
            let sid = try await client.startSession(title: "MusePool · Test")
            check(sid == "s1", "startSession returns id")
            let gw = dialer.lastGateway!
            let renamed = await gw.sessions.last?["title"] as? String
            check(renamed == "MusePool · Test", "startSession renames the new chat")
            try await client.send(sessionId: sid, text: "hello")
            // chat.stream is fire-and-forget; the next unary call is processed after it by the single gateway loop.
            _ = try await client.history(sessionId: sid, limit: 1, beforeSeq: nil)
            let seenAll = await gw.seen
            let sent = seenAll.first { $0.request.path == "/chat/stream" } ?? seenAll.last!
            check(sent.request.path == "/chat/stream", "send uses chat.stream")
            let body = (try? JSONSerialization.jsonObject(with: sent.request.body)) as? [String: Any] ?? [:]
            check((body["node_id"] as? String) == "node1" && (body["session_id"] as? String) == "s1" && ((body["items"] as? [[String: Any]])?.first?["text"] as? String) == "hello", "chat.stream body shape")
            let hist = try await client.history(sessionId: sid, limit: 20, beforeSeq: nil)
            check(hist.count == 2 && hist[0].role == "user" && hist[1].role == "assistant" && hist[1].text == "Hello from the fake VM" && hist[1].final, "history maps events (isolates stripped)")
            check(hist[1].isReply(after: hist[0].seq), "assistant reply counts as reply after baseline")
            await gw.setApprovals([["approval_id": "ap1", "status": "pending", "requested_at_ms": 5, "message_revision": 2,
                                    "display": ["title": "{assistant} wants to send an email", "summary": "to budi@example.com"],
                                    "decision_options": ["allow_once", ["kind": "allow_always", "label_text": "Always", "scope": "domain"], "deny"]]])
            let aps = try await client.approvals()
            check(aps.count == 1 && aps[0].title == "Muse wants to send an email" && aps[0].options.count == 3 && aps[0].accountId == acc, "approvals normalised and tagged with account")
            try await client.decide(aps[0], option: aps[0].options[1])
            let decided = await gw.decided
            check(decided.count == 1 && decided[0].0 == "ap1" && (decided[0].1["decision"] as? String) == "allow_always" && (decided[0].1["allow_always_scope"] as? String) == "domain" && (decided[0].1["expected_message_revision"] as? NSNumber)?.intValue == 2, "decide body like the bridge")
            let decidePath = await gw.seen.last?.request.path
            check(decidePath == "/approvals/ap1/decide", "decide path param filled")
            let unread = try await client.unreadCount()
            check(unread == 2, "unread count")
            let cached = await client.cachedTokens
            check(cached?.hatchToken == "HT", "tokens cached after connect")
            await client.close()
            let online = await client.isOnline
            check(!online, "client offline after close")
        } catch { check(false, "client test threw \(error)") }

        // 403 on upgrade -> auth error (after one refresh attempt with cached tokens)
        let d403 = FakeDialer([.status(403), .status(403)])
        let c403 = MuseGatewayClient(accountId: UUID(), nodeId: "n", routes: routes, cookies: FixedCookies(header: cookie), http: http, dialer: d403, sleeper: FastSleeper(),
                                     cachedTokens: HatchTokens(vmId: "vm9", accessToken: "old", hatchToken: "old"))
        do { _ = try await c403.connect(); check(false, "403 should throw") }
        catch { check((error as? GatewayError)?.kind == "auth" && d403.urls.count == 2, "403 upgrade: refresh once, then auth error") }

        // Persistent 503 -> vmUnavailable after deadline
        let d503 = FakeDialer([.status(503), .status(503), .status(503), .status(503)])
        let c503 = MuseGatewayClient(accountId: UUID(), nodeId: "n", routes: routes, cookies: FixedCookies(header: cookie), http: http, dialer: d503, sleeper: FastSleeper())
        do { _ = try await c503.connect(); check(false, "503 should throw") }
        catch { if case GatewayError.vmUnavailable? = error as? GatewayError { check(d503.urls.count == 3, "503 x3 -> vmUnavailable after 2 retries") } else { check(false, "503 error kind \(error)") } }

        // Missing cookie -> auth
        let cNo = MuseGatewayClient(accountId: UUID(), nodeId: "n", routes: routes, cookies: FixedCookies(header: "", failing: true), http: http, dialer: FakeDialer([]), sleeper: FastSleeper())
        do { _ = try await cNo.connect(); check(false, "no cookie should throw") }
        catch { check((error as? GatewayError)?.kind == "auth", "no cookie -> auth") }
    }

    // MARK: ChatMessage / ChatSession / Approval parsing
    let draft = ChatMessage(event: ["event_name": "message.assistant", "seq": 9, "payload": ["display_text": "still writing", "message_id": "m9"]])
    check(draft != nil && draft!.final == false && draft!.role == "assistant", "assistant without status is a draft")
    let push = ChatMessage(event: ["event_name": "message.assistant", "seq": 10, "payload": ["content": "proaktif", "message_id": "m10", "status": "completed", "reply_to_message_id": "m10"]])
    check(push?.push == true && push?.isReply(after: 0) == false, "self-referencing assistant message is a push, not a reply")
    check(ChatMessage(event: ["event_name": "delta.presentation", "seq": 1]) == nil, "presentation events skipped")
    check(ChatMessage(event: ["event_name": "message.user", "seq": 2, "payload": ["display_text": "  [[hatch_widget:abc]]  "]]) == nil, "widget-only text dropped")
    let withFile = ChatMessage(event: ["event_name": "message.user", "seq": 3, "payload": ["display_text": "", "metadata": ["attachments": [["path": "a.png"]]]]])
    check(withFile?.text == "[1 attachment]", "attachment-only message gets a placeholder")
    let sess = [ChatSession(raw: ["session_id": "b", "is_thread": true, "title": "B", "updated_at_ms": 2])!,
                ChatSession(raw: ["session_id": "p", "is_thread": true, "title": "P", "pinned": true, "updated_at_ms": 1])!,
                ChatSession(raw: ["session_id": "main", "is_primary": true, "updated_at_ms": 0])!,
                ChatSession(raw: ["session_id": "n", "is_thread": true, "title": "N", "updated_at_ms": 9])!]
    check(ChatSession.sorted(sess).map { $0.id } == ["main", "p", "n", "b"], "sessions sort: main, pinned, newest")
    let aps = Approval.normalize(["pending_approvals": [
        ["approval_id": "x", "requested_at_ms": 1, "display": ["title": "old"]],
        ["approval_id": "x", "requested_at_ms": 5, "display": ["title": "new"], "decision_options": [["kind": "deny"]]],
        ["approval_id": "e", "expires_at_ms": 10, "display": ["title": "expired"]],
        ["approval_id": "d", "status": "decided", "display": ["title": "done"]]]], nowMs: 100)
    check(aps.count == 1 && aps[0].title == "new" && aps[0].options == [ApprovalOption(kind: "deny", label: "deny")], "approvals: newest wins, expired and decided dropped")
    check(Approval.normalize(["pending": [["approval_id": "q"]]], nowMs: 0).first?.options.map { $0.kind } == ["allow_once", "deny"], "default options when none given")

    // MARK: Handoff
    check(Handoff.compose(prior: [], text: "hello") == "hello", "handoff: no prior -> plain text")
    let prior = [HandoffLine(role: "user", accountLabel: "A", text: "Question 1"), HandoffLine(role: "assistant", accountLabel: "Account A", text: "Answer 1")]
    let h = Handoff.compose(prior: prior, text: "Go on")
    check(h.hasPrefix("[Context from MusePool: this part of the conversation was previously answered by another muse.ai account. Continue from this transcript.]\nUser: Question 1\nMuse (Account A): Answer 1\n[End of context]\n\nGo on"), "handoff format matches Muara's structure")
    let long = String(repeating: "x", count: 2000)
    let h2 = Handoff.compose(prior: [HandoffLine(role: "assistant", accountLabel: "A", text: long)], text: "t")
    check(h2.contains("x…") && !h2.contains(String(repeating: "x", count: 1500)), "handoff: each message cut to 1500 chars")
    var many: [HandoffLine] = []
    for i in 0..<20 { many.append(HandoffLine(role: "user", accountLabel: "A", text: "\(i):" + String(repeating: "y", count: 1000))) }
    let h3 = Handoff.compose(prior: many, text: "t")
    check(h3.count < 6_300 && h3.contains("19:") && !h3.contains("\n0:"), "handoff: total <= 6000 keeps the newest lines")

    // MARK: Router + cooldown
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func mk(_ label: String, _ order: Int, _ priority: Int, enabled: Bool = true, state: AccountState = .online, cooldown: Date? = nil) -> Account {
        var a = Account(label: label, colorIndex: order, order: order, source: .paste)
        a.state = state; a.priority = priority; a.enabled = enabled; a.cooldownUntil = cooldown
        return a
    }
    let a1 = mk("A1", 0, 2)
    let a2 = mk("A2", 1, 1)
    let a3 = mk("A3", 2, 0, enabled: false)
    let a4 = mk("A4", 3, 3, state: .cooldown, cooldown: now.addingTimeInterval(60))
    let pool = [a1, a2, a3, a4]
    check(PoolRouter.order(accounts: pool, mode: .switchMode, strategy: .priority, activeId: a1.id, roundRobin: 0, now: now) == [a1.id], "switch mode: only the active account")
    check(PoolRouter.order(accounts: pool, mode: .switchMode, strategy: .priority, activeId: a4.id, roundRobin: 0, now: now) == [], "switch mode: active in cooldown -> nothing")
    check(PoolRouter.order(accounts: pool, mode: .merge, strategy: .priority, activeId: nil, roundRobin: 0, now: now) == [a2.id, a1.id], "merge priority: lowest priority number first, disabled/cooldown excluded")
    check(PoolRouter.order(accounts: pool, mode: .merge, strategy: .roundRobin, activeId: nil, roundRobin: 1, now: now) == [a2.id, a1.id], "merge round robin rotates by counter")
    check(PoolRouter.order(accounts: pool, mode: .merge, strategy: .priority, activeId: nil, roundRobin: 0, now: now.addingTimeInterval(120)).count == 3, "cooldown expiry makes the account available again")
    check(Cooldown.seconds(for: .auth) == 600 && Cooldown.seconds(for: .gateway(status: 429)) == 120 && Cooldown.seconds(for: .gateway(status: 502)) == 30 && Cooldown.seconds(for: .timeout) == 30 && Cooldown.seconds(for: .gateway(status: 404)) == 0, "cooldown table matches Muara")
    check(FailureKind(GatewayError.vmUnavailable("x")) == .gateway(status: 503) && FailureKind(GatewayError.auth("x")) == .auth && FailureKind(NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)) == .timeout, "failure kind mapping")

    // MARK: ThreadStore
    let store = ThreadStore()
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("musepool-threads-\(UUID().uuidString)/threads.json")
    store.load(from: tmp)
    var t = store.create(title: "Holiday plan", now: now)
    t.append(ChatMessage(seq: 0, role: "user", text: "Q1", accountId: a1.id), now: now)
    t.markSynced(a1.id)
    t.append(ChatMessage(seq: 5, role: "assistant", text: "R1", accountId: a1.id, accountLabel: "A1"), now: now)
    t.markSynced(a1.id)
    t.lastAccountId = a1.id
    t.sessions[a1.id] = "s-a1"
    check(t.needsHandoff(to: a2.id) && !t.needsHandoff(to: a1.id), "handoff needed only for a different account")
    let lines = t.handoffPrior(for: a2.id, labels: [a1.id: "A1"])
    check(lines.count == 2 && lines[1].accountLabel == "A1" && lines[1].role == "assistant", "handoff prior includes the other account's lines")
    check(t.handoffPrior(for: a1.id, labels: [:]).isEmpty, "own account has nothing to hand over")
    store.update(t)
    try! store.save()
    let store2 = ThreadStore()
    store2.load(from: tmp)
    check(store2.threads.count == 1 && store2.threads[0].sessions[a1.id] == "s-a1" && store2.threads[0].messages.count == 2 && store2.threads[0].synced[a1.id] == 2, "thread store round trip")
    store2.forgetAccount(a1.id)
    check(store2.threads[0].sessions.isEmpty && store2.threads[0].lastAccountId == nil && store2.threads[0].messages.count == 2, "forgetAccount drops mappings, keeps transcript")
    check(ThreadStore.remoteTitle("  Holiday ") == "MusePool · Holiday" && ThreadStore.remoteTitle("") == "MusePool · Conversation", "remote title")

    // MARK: TurnEngine with demo backends
    runAsync {
        let factory = DemoFactory()
        var cfg = TurnConfig()
        cfg.pollInterval = 0.02
        cfg.quietAfterReply = 0.1
        cfg.firstReplyWait = 3
        cfg.connectTimeout = 2
        cfg.sendTimeout = 2
        let engine = TurnEngine(factory: factory, config: cfg)
        var settings = PoolSettings()
        settings.mode = .switchMode
        settings.activeAccountId = a1.id
        let accounts = [a1, a2]
        var thread = PoolThread(title: "Test", now: now)

        // 1. Switch mode, first turn
        var r = await engine.run(text: "Hello", thread: thread, accounts: accounts, settings: settings)
        check(r.usedAccountId == a1.id, "switch: active account answers")
        check(r.thread.messages.count == 2 && r.thread.messages[0].role == "user" && r.thread.messages[1].role == "assistant" && r.thread.messages[1].accountId == a1.id, "switch: user + reply stored with account")
        check(r.thread.sessions[a1.id] == "demo-session-1" && r.thread.lastAccountId == a1.id, "switch: session created and mapped")
        check(r.events.contains(.thinking(a1.id)) && r.events.contains(.idle(a1.id, replied: true)) && !r.events.contains { if case .handoff = $0 { return true }; return false }, "switch: thinking/idle, no handoff on first turn")
        check(r.outcomes.last?.state == .online && r.outcomes.last?.turnDelta == 1 && r.outcomes.last?.vmId?.hasPrefix("demo-") == true, "switch: outcome online, turn counted")
        thread = r.thread

        // 2. Switch to A2 -> handoff
        settings.activeAccountId = a2.id
        r = await engine.run(text: "Continue", thread: thread, accounts: accounts, settings: settings)
        check(r.usedAccountId == a2.id, "switch: new active account used")
        check(r.events.contains(.handoff(to: a2.id, lines: 2)), "handoff emitted with 2 prior lines")
        let sentToA2 = await factory.demo(a2.id).sent
        check(sentToA2.count == 1 && sentToA2[0].text.hasPrefix("[Context from MusePool") && sentToA2[0].text.hasSuffix("Continue") && sentToA2[0].text.contains("Muse (A1):"), "A2 received the transcript hand-over")
        check(r.thread.messages.last?.text.contains("received context") == true && r.thread.messages.last?.accountId == a2.id, "A2's reply stored")
        check(r.thread.sessions.count == 2 && r.thread.synced[a2.id] == r.thread.messages.count, "A2 mapped and synced")
        thread = r.thread

        // 3. Back to A1: only lines since A1 last saw the thread are handed over
        settings.activeAccountId = a1.id
        r = await engine.run(text: "Back", thread: thread, accounts: accounts, settings: settings)
        check(r.events.contains(.handoff(to: a1.id, lines: 2)), "handoff back to A1 only carries the A2 exchange")
        let sentToA1 = await factory.demo(a1.id).sent
        check(sentToA1.count == 2 && sentToA1[1].text.contains("Muse (A2):") && !sentToA1[1].text.contains("Hello"), "A1 hand-over excludes what it already knows")
        thread = r.thread

        // 4. Merge mode failover: A2 (priority 1) fails to connect -> A1 answers, A2 cooldown
        settings.mode = .merge
        settings.strategy = .priority
        await factory.demo(a2.id).failNext("connect", with: .gateway(status: 503, message: "down"))
        r = await engine.run(text: "Who?", thread: thread, accounts: accounts, settings: settings)
        check(r.usedAccountId == a1.id, "merge: failover to the next account")
        check(r.events.contains(.failover(from: a2.id, to: a1.id, reason: "gateway error (503)")), "failover event with reason")
        let cd = r.outcomes.first { $0.accountId == a2.id }
        check(cd?.state == .cooldown && cd?.cooldownUntil != nil && cd?.errorDelta == 1, "failed account gets a 30 s cooldown")
        check(r.thread.messages.contains { $0.kind == "note" && $0.text.contains("Redirected from A2") }, "failover note added to transcript")
        thread = r.thread

        // 5. Send failure -> no failover (message may have gone out)
        await factory.demo(a1.id).failNext("send", with: .timeout("slow"))
        settings.mode = .switchMode
        settings.activeAccountId = a1.id
        let before = await factory.demo(a2.id).sent.count
        r = await engine.run(text: "Lost?", thread: thread, accounts: accounts, settings: settings)
        check(r.usedAccountId == nil && r.events.contains { if case .failed(let id, _) = $0 { return id == a1.id }; return false }, "send failure reports failed")
        let afterCount = await factory.demo(a2.id).sent.count
        check(afterCount == before, "no failover after a send attempt in switch mode")

        // 6. Auth failure -> auth_needed with 600 s cooldown
        await factory.demo(a1.id).failNext("connect", with: .auth("expired"))
        r = await engine.run(text: "x", thread: thread, accounts: accounts, settings: settings)
        let auth = r.outcomes.first { $0.accountId == a1.id }
        let authCooldown = auth?.cooldownUntil?.timeIntervalSinceNow ?? 0
        check(auth?.state == .authNeeded && authCooldown > 500 && authCooldown <= 600, "auth failure -> auth_needed with 600 s cooldown")

        // 7. Not-found session -> recreated
        var ghost = thread
        ghost.sessions[a1.id] = "ghost-session"
        r = await engine.run(text: "again", thread: ghost, accounts: accounts, settings: settings)
        check(r.usedAccountId == a1.id && r.thread.sessions[a1.id] != "ghost-session", "missing remote session is recreated")

        // 8. Nothing available
        var empty = settings
        empty.activeAccountId = a4.id
        r = await engine.run(text: "x", thread: thread, accounts: pool, settings: empty, now: { now })
        check(r.usedAccountId == nil && r.events == [.failed(nil, "No account is available. Check the logins or wait for the cooldown to end.")], "no available account -> failed")

        // 9. Round robin advances between turns
        settings.mode = .merge
        settings.strategy = .roundRobin
        let r1 = await engine.run(text: "a", thread: thread, accounts: accounts, settings: settings)
        let r2 = await engine.run(text: "b", thread: r1.thread, accounts: accounts, settings: settings)
        check(r1.usedAccountId != r2.usedAccountId, "round robin alternates accounts")
    }

    // MARK: Export bundle
    let payload = ExportPayload(accounts: [ExportAccount(label: "Primary", priority: 1, vmId: "vm1", cookieHeader: "hatch_sess=abc; datr=d"),
                                           ExportAccount(label: "Backup", enabled: false, cookieHeader: "hatch_sess=zzz")], source: "muara", createdAt: now)
    do {
        let sealed = try ExportBundle.seal(payload, passphrase: "strong-passphrase", iterations: 1000)
        check(sealed.prefix(4) == Data("MPX1".utf8) && sealed.count > 60, "export: magic + salt + nonce + ciphertext")
        check(!String(decoding: sealed, as: UTF8.self).contains("hatch_sess"), "export: cookies not visible in the sealed bytes")
        let opened = try ExportBundle.open(sealed, passphrase: "strong-passphrase", iterations: 1000)
        check(opened == payload, "export: round trip")
        let text = ExportBundle.encodeText(sealed)
        let reopened = try ExportBundle.open(ExportBundle.decodeText(text + "\n"), passphrase: "strong-passphrase", iterations: 1000)
        check(reopened == payload, "export: base64 text round trip")
        do { _ = try ExportBundle.open(sealed, passphrase: "wrong-passphrase", iterations: 1000); check(false, "wrong passphrase should fail") }
        catch { check(error as? ExportError == .badPassphrase, "export: wrong passphrase -> badPassphrase") }
        var tampered = Data(sealed)
        tampered[tampered.count - 1] ^= 1
        do { _ = try ExportBundle.open(tampered, passphrase: "strong-passphrase", iterations: 1000); check(false, "tampered should fail") }
        catch { check(error as? ExportError == .badPassphrase, "export: tampered -> badPassphrase") }
        do { _ = try ExportBundle.open(Data("garbage".utf8), passphrase: "strong-passphrase"); check(false, "garbage should fail") }
        catch { check(error as? ExportError == .badFormat, "export: garbage -> badFormat") }
        do { _ = try ExportBundle.seal(payload, passphrase: "short"); check(false, "weak passphrase should fail") }
        catch { check(error as? ExportError == .weakPassphrase, "export: short passphrase rejected") }
        let s1 = try ExportBundle.seal(payload, passphrase: "strong-passphrase", iterations: 1000)
        check(s1 != sealed, "export: fresh salt/nonce each time")
    } catch { check(false, "export threw \(error)") }

    // MARK: Settings additions + widget snapshot
    let ps = PoolSettings()
    check(ps.nodeId.count == 16 && ps.nodeId.allSatisfy { $0.isHexDigit } && !ps.nativeChat && ps.confirmHandoff, "settings: node id generated, native chat off by default")
    let legacy = try! JSONDecoder().decode(PoolSettings.self, from: Data("{\"mode\":\"merge\"}".utf8))
    check(legacy.mode == .merge && legacy.nodeId.count == 16, "settings: legacy JSON gets a node id")
    var ws = PoolSettings(); ws.activeAccountId = a2.id
    let snap = WidgetSnapshot(accounts: [a1, a2, a3, a4], settings: ws, pendingApprovals: 1, now: now)
    check(snap.rows.map { $0.label } == ["A1", "A2", "A4"] && snap.active?.id == a2.id && snap.next?.id == a4.id && snap.rows[2].state == .cooldown, "widget snapshot: enabled rows, active, next, state")
    check(try! WidgetSnapshot.decode(try! snap.encoded()) == snap, "widget snapshot round trip")
    check(WidgetSnapshot.action(for: WidgetSnapshot.switchURL(a1.id)) == .switchTo(a1.id) && WidgetSnapshot.action(for: WidgetSnapshot.nextURL) == .next && WidgetSnapshot.action(for: URL(string: "https://x")!) == nil && WidgetSnapshot.action(for: URL(string: "musepool://switch/bukan-uuid")!) == nil, "deep link parsing")

    // MARK: Real gateway client end to end through TurnEngine (fake VM, real protocol stack)
    runAsync {
        let http = FakeHTTP(["/api/session": (200, "{\"vm_id\":\"vm9\"}"), "/api/auth/check": (200, "{\"access_token\":\"AT\"}"),
                             "/api/hatch/token": (200, "{\"token\":\"HT\"}")])
        let dialer = FakeDialer([])
        struct Factory: MuseBackendFactory {
            let make: @Sendable (Account) -> MuseBackend
            func backend(for account: Account) async -> MuseBackend { make(account) }
        }
        let factory = Factory { acc in
            MuseGatewayClient(accountId: acc.id, nodeId: "n", routes: routes, cookies: FixedCookies(header: cookie), http: http, dialer: dialer, sleeper: FastSleeper())
        }
        var cfg = TurnConfig()
        cfg.pollInterval = 0.02
        cfg.quietAfterReply = 0.1
        cfg.firstReplyWait = 3
        let engine = TurnEngine(factory: factory, config: cfg)
        var settings = PoolSettings()
        settings.activeAccountId = a1.id
        let r = await engine.run(text: "Hello VM", thread: PoolThread(title: "E2E", now: now), accounts: [a1], settings: settings)
        check(r.usedAccountId == a1.id && r.thread.messages.last?.text == "Hello from the fake VM", "end to end: Noise + protobuf + routes + turn engine")
        check(r.thread.sessions[a1.id] == "s1", "end to end: thread created on the fake VM")
        let gw = dialer.lastGateway!
        let paths = await gw.seen.map { String($0.request.path.split(separator: "?").first!) }
        check(paths.prefix(5) == ["/identity", "/session/start", "/session/rename", "/chat/history", "/chat/stream"], "end to end: call order identity, start, rename, history baseline, stream (\(paths.prefix(5)))")
    }
}
