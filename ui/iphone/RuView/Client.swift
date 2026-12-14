import Foundation
import Combine

enum ConnectionState: String, Equatable {
    case idle, connecting, live, reconnecting, offline
}

// The wire names below come from the sensing server's SensingUpdate and
// VitalSigns types. Unknown fields are intentionally ignored for compatibility.
struct SensingFrame: Decodable {
    let type: String?
    let timestamp: Double?
    let source: String?
    let tick: UInt64?
    let nodes: [SensingNode]
    let features: SensingFeatures?
    let classification: SensingClassification?
    let vitalSigns: SensingVitals?
    let estimatedPersons: Int?
    let persons: [SensingPerson]
    let poseKeypoints: [[Double]]?
    let posture: String?
    let signalQualityScore: Double?
    let ageMilliseconds: Double?
    let status: String?

    var personCount: Int? {
        if let count = estimatedPersons, count >= 0 { return count }
        if !persons.isEmpty { return persons.count }
        if classification?.presence == false { return 0 }
        return nil
    }
    var meanRSSI: Double? { features?.meanRSSI }
    var breathingBPM: Double? { vitalSigns?.breathingRateBPM }
    var heartRateBPM: Double? { vitalSigns?.heartRateBPM }

    private enum CodingKeys: String, CodingKey {
        case type, timestamp, source, tick, nodes, features, classification, persons, posture, status
        case vitalSigns = "vital_signs"
        case estimatedPersons = "estimated_persons"
        case poseKeypoints = "pose_keypoints"
        case signalQualityScore = "signal_quality_score"
        case ageMilliseconds = "age_ms"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        timestamp = try c.decodeIfPresent(Double.self, forKey: .timestamp)
        source = try c.decodeIfPresent(String.self, forKey: .source)
        tick = try c.decodeIfPresent(UInt64.self, forKey: .tick)
        nodes = Array((try c.decodeIfPresent([SensingNode].self, forKey: .nodes) ?? []).prefix(256))
        features = try c.decodeIfPresent(SensingFeatures.self, forKey: .features)
        classification = try c.decodeIfPresent(SensingClassification.self, forKey: .classification)
        vitalSigns = try c.decodeIfPresent(SensingVitals.self, forKey: .vitalSigns)
        estimatedPersons = try c.decodeIfPresent(Int.self, forKey: .estimatedPersons)
        persons = Array((try c.decodeIfPresent([SensingPerson].self, forKey: .persons) ?? []).prefix(256))
        poseKeypoints = try c.decodeIfPresent([[Double]].self, forKey: .poseKeypoints)
        posture = try c.decodeIfPresent(String.self, forKey: .posture)
        signalQualityScore = try c.decodeIfPresent(Double.self, forKey: .signalQualityScore)
        ageMilliseconds = try c.decodeIfPresent(Double.self, forKey: .ageMilliseconds)
        status = try c.decodeIfPresent(String.self, forKey: .status)
    }
}

struct SensingNode: Decodable, Identifiable {
    let nodeID: Int
    let rssiDBM: Double?
    let position: [Double]
    let amplitude: [Double]
    let subcarrierCount: Int?
    var id: Int { nodeID }

    private enum CodingKeys: String, CodingKey {
        case nodeID = "node_id", rssiDBM = "rssi_dbm"
        case position, amplitude
        case subcarrierCount = "subcarrier_count"
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nodeID = try c.decode(Int.self, forKey: .nodeID)
        rssiDBM = try c.decodeIfPresent(Double.self, forKey: .rssiDBM)
        position = Array((try c.decodeIfPresent([Double].self, forKey: .position) ?? []).prefix(3))
        amplitude = Array((try c.decodeIfPresent([Double].self, forKey: .amplitude) ?? []).prefix(1024))
        subcarrierCount = try c.decodeIfPresent(Int.self, forKey: .subcarrierCount)
    }
}

struct SensingFeatures: Decodable {
    let meanRSSI: Double?
    let variance: Double?
    let motionBandPower: Double?
    let breathingBandPower: Double?
    let dominantFrequencyHZ: Double?
    private enum CodingKeys: String, CodingKey {
        case meanRSSI = "mean_rssi", variance
        case motionBandPower = "motion_band_power"
        case breathingBandPower = "breathing_band_power"
        case dominantFrequencyHZ = "dominant_freq_hz"
    }
}

struct SensingClassification: Decodable {
    let presence: Bool?
    let motionLevel: String?
    let confidence: Double?
    private enum CodingKeys: String, CodingKey {
        case presence, confidence
        case motionLevel = "motion_level"
    }
}

struct SensingVitals: Decodable {
    let breathingRateBPM: Double?
    let heartRateBPM: Double?
    let breathingConfidence: Double?
    let heartbeatConfidence: Double?
    let signalQuality: Double?
    private enum CodingKeys: String, CodingKey {
        case breathingRateBPM = "breathing_rate_bpm"
        case heartRateBPM = "heart_rate_bpm"
        case breathingConfidence = "breathing_confidence"
        case heartbeatConfidence = "heartbeat_confidence"
        case signalQuality = "signal_quality"
    }
}

struct SensingPerson: Decodable, Identifiable {
    let id: Int
    let confidence: Double?
    let keypoints: [PosePoint]
    let position: [Double]
    let zone: String?
    let motionScore: Double?
    let pose: String?
    private enum CodingKeys: String, CodingKey {
        case id, confidence, keypoints, position, zone, pose
        case motionScore = "motion_score"
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        confidence = try c.decodeIfPresent(Double.self, forKey: .confidence)
        keypoints = Array((try c.decodeIfPresent([PosePoint].self, forKey: .keypoints) ?? []).prefix(128))
        position = Array((try c.decodeIfPresent([Double].self, forKey: .position) ?? []).prefix(3))
        zone = try c.decodeIfPresent(String.self, forKey: .zone)
        motionScore = try c.decodeIfPresent(Double.self, forKey: .motionScore)
        pose = try c.decodeIfPresent(String.self, forKey: .pose)
    }
}

struct PosePoint: Decodable {
    let name: String?
    let x: Double?
    let y: Double?
    let z: Double?
    let confidence: Double?
}

struct SignalSample: Identifiable {
    let id: UUID
    let time: Date
    let rssi: Double?
    let motion: Double?

    init(id: UUID = UUID(), time: Date, rssi: Double?, motion: Double?) {
        self.id = id
        self.time = time
        self.rssi = rssi
        self.motion = motion
    }
}

private struct ServerStatus: Decodable {
    let status: String?
    let source: String?
    let sourceState: String?
    let waitingForFrames: Bool?
    let lastFrameAgeMilliseconds: Double?
    private enum CodingKeys: String, CodingKey {
        case status, source
        case sourceState = "source_state"
        case waitingForFrames = "waiting_for_frames"
        case lastFrameAgeMilliseconds = "last_frame_age_ms"
    }
}

private enum ClientError: LocalizedError {
    case token, response, oversized, http(Int)
    var errorDescription: String? {
        switch self {
        case .token: return "The API token contains unsupported characters. Paste the token only."
        case .response: return "The server did not return a valid RuView response. Check its address and port."
        case .oversized: return "The server returned a frame that is too large for this app."
        case .http(let code):
            switch code {
            case 301...399: return "The server redirected this request. Enter its final address to connect securely."
            case 401, 403: return "The server rejected the API token. Check the token in Connection settings."
            case 404: return "RuView was not found at this address. Use the sensing server's HTTP port."
            case 421: return "The server blocked this hostname. Add it to SENSING_ALLOWED_HOSTS on your server."
            default: return "The server returned HTTP \(code). Waiting to reconnect."
            }
        }
    }
    var isPermanent: Bool {
        switch self {
        case .token, .response, .oversized: return true
        case .http(let code): return (300...499).contains(code) && code != 408 && code != 429
        }
    }
}

// Never follow a redirect with a user's bearer token or silently change the
// selected server. TLS certificate validation retains URLSession's defaults.
private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor
final class RuViewClient: ObservableObject {
    @Published private(set) var connectionState: ConnectionState = .idle
    @Published private(set) var latest: SensingFrame?
    @Published private(set) var history: [SignalSample] = []
    @Published private(set) var statusMessage = "Connect to your RuView server, or open the separate demo."
    @Published private(set) var sourceIsSimulated = false
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var isStale = false

    private var connectionTask: Task<Void, Never>?
    private var statusTask: Task<Void, Never>?
    private var freshnessTask: Task<Void, Never>?
    private var socket: URLSessionWebSocketTask?
    private var session: URLSession?
    private let delegate = NoRedirectDelegate()
    private let decoder = JSONDecoder()
    private var generation = UUID()
    private var running = false
    private var serverStatus: ServerStatus?
    private var lastFrameIdentity: String?
    private var lastFrameArrival: Date?
    private var lastHistoryTime: Date?
    private let maximumPayloadBytes = 1_048_576

    func connect(baseURL: String, token: String) async {
        disconnect()
        do {
            let base = try ConnectionSettings.canonicalURL(baseURL)
            let credential = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard credential.utf8.count <= 4096,
                  credential.unicodeScalars.allSatisfy({ (33...126).contains($0.value) }) else {
                throw ClientError.token
            }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 12
            configuration.waitsForConnectivity = false
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.urlCache = nil
            configuration.urlCredentialStorage = nil
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
            self.session = session
            running = true
            connectionState = .connecting
            statusMessage = "Checking your RuView server…"
            let current = generation
            connectionTask = Task { [weak self] in
                if let self = self {
                    await self.run(base: base, token: credential, session: session, generation: current)
                }
            }
            freshnessTask = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
                    guard let self = self, self.isCurrent(current) else { return }
                    if let last = self.lastFrameArrival, Date().timeIntervalSince(last) > 10 {
                        self.clearCurrentData(stale: true, message: "No fresh sensor frames. Waiting for the server to resume.")
                    }
                }
            }
        } catch {
            connectionState = .offline
            statusMessage = error.localizedDescription
        }
    }

    func disconnect() {
        generation = UUID()
        running = false
        connectionTask?.cancel()
        statusTask?.cancel()
        freshnessTask?.cancel()
        socket?.cancel(with: .normalClosure, reason: nil)
        session?.invalidateAndCancel()
        connectionTask = nil
        statusTask = nil
        freshnessTask = nil
        socket = nil
        session = nil
        serverStatus = nil
        lastFrameIdentity = nil
        lastFrameArrival = nil
        lastHistoryTime = nil
        latest = nil
        history = []
        lastUpdated = nil
        sourceIsSimulated = false
        isStale = false
        connectionState = .idle
        statusMessage = "Disconnected. Connect when your RuView server is ready."
    }

    private func isCurrent(_ id: UUID) -> Bool { running && generation == id && !Task.isCancelled }

    private func run(base: URL, token: String, session: URLSession, generation id: UUID) async {
        var failures = 0
        while isCurrent(id) {
            do {
                let health: ServerStatus = try await get("health", base: base, token: "", session: session)
                guard isCurrent(id) else { return }
                guard health.status != nil else { throw ClientError.response }
                let status: ServerStatus = try await get("api/v1/status", base: base, token: token, session: session)
                guard isCurrent(id) else { return }
                apply(status: status)
                let initial: SensingFrame = try await get("api/v1/sensing/latest", base: base, token: token, session: session)
                guard isCurrent(id) else { return }
                apply(frame: initial)

                var request = request("ws/sensing", base: base, token: token)
                guard let httpURL = request.url,
                      var components = URLComponents(url: httpURL, resolvingAgainstBaseURL: false) else {
                    throw ClientError.response
                }
                components.scheme = components.scheme == "https" ? "wss" : "ws"
                guard let wsURL = components.url else { throw ClientError.response }
                request.url = wsURL
                let ws = session.webSocketTask(with: request)
                ws.maximumMessageSize = maximumPayloadBytes
                socket = ws
                ws.resume()
                statusTask?.cancel()
                statusTask = Task { [weak self] in
                    if let self = self {
                        await self.pollStatus(base: base, token: token, session: session, socket: ws, generation: id)
                    }
                }
                while isCurrent(id), socket === ws {
                    let message = try await ws.receive()
                    guard isCurrent(id), socket === ws else { return }
                    let data: Data
                    switch message {
                    case .data(let bytes): data = bytes
                    case .string(let string): data = Data(string.utf8)
                    @unknown default: continue
                    }
                    guard data.count <= maximumPayloadBytes else { throw ClientError.oversized }
                    // The topic also carries edge_vitals and WASM events. These
                    // must never replace a complete sensing update.
                    guard let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                          envelope["type"] as? String == "sensing_update",
                          let frame = try? decoder.decode(SensingFrame.self, from: data) else { continue }
                    failures = 0
                    apply(frame: frame)
                }
            } catch {
                guard isCurrent(id) else { return }
                if let error = error as? ClientError, error.isPermanent {
                    stop(error: error)
                    return
                }
                clearCurrentData(stale: lastUpdated != nil, message: friendly(error))
            }
            guard isCurrent(id) else { return }
            statusTask?.cancel()
            socket?.cancel(with: .goingAway, reason: nil)
            socket = nil
            failures += 1
            connectionState = .reconnecting
            let delay = min(15, pow(2, Double(min(failures - 1, 4))))
            do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) } catch { return }
        }
    }

    private func pollStatus(base: URL, token: String, session: URLSession,
                            socket ws: URLSessionWebSocketTask, generation id: UUID) async {
        var failures = 0
        while isCurrent(id), socket === ws {
            do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { return }
            guard isCurrent(id), socket === ws else { return }
            do {
                let status: ServerStatus = try await get("api/v1/status", base: base, token: token, session: session)
                guard isCurrent(id), socket === ws else { return }
                failures = 0
                apply(status: status)
            } catch {
                guard isCurrent(id), socket === ws else { return }
                if let error = error as? ClientError, error.isPermanent { stop(error: error); return }
                failures += 1
                if failures >= 2 {
                    clearCurrentData(stale: lastUpdated != nil, message: "Connection interrupted. Reconnecting…")
                    ws.cancel(with: .goingAway, reason: nil)
                    return
                }
            }
        }
    }

    private func apply(status: ServerStatus) {
        serverStatus = status
        sourceIsSimulated = status.sourceState == "synthetic" || Self.isSynthetic(status.source)
            || Self.isSynthetic(latest?.source)
        if status.sourceState == "stale" || status.source?.hasSuffix(":offline") == true
            || (status.lastFrameAgeMilliseconds ?? 0) > 10_000 {
            clearCurrentData(stale: true, message: "The server is connected, but its sensor data is stale.")
        } else if status.sourceState == "disconnected" || status.waitingForFrames == true {
            clearCurrentData(stale: false, message: "Server connected. Waiting for sensor frames.")
        }
    }

    private func apply(frame: SensingFrame) {
        if frame.status == "stale" || (frame.ageMilliseconds ?? 0) > 10_000
            || frame.source?.hasSuffix(":offline") == true {
            clearCurrentData(stale: true, message: "Sensor data is stale. Waiting for a fresh frame.")
            return
        }
        if frame.status != nil && frame.type != "sensing_update" {
            clearCurrentData(stale: false, message: "Server connected. No sensor data yet.")
            return
        }
        guard frame.type == "sensing_update", frame.features != nil || frame.classification != nil else { return }
        if serverStatus?.sourceState == "stale" || serverStatus?.sourceState == "disconnected"
            || serverStatus?.waitingForFrames == true { return }
        if let stamp = frame.timestamp, abs(Date().timeIntervalSince1970 - stamp) > 30 {
            clearCurrentData(stale: true, message: "Frame time is out of date. Check the server's clock and sensors.")
            return
        }
        let identity = "\(frame.source ?? "")|\(frame.tick.map { String($0) } ?? "")|\(frame.timestamp.map { String($0) } ?? "")"
        guard identity != lastFrameIdentity else { return }
        lastFrameIdentity = identity
        let now = Date()
        lastFrameArrival = now
        lastUpdated = now
        isStale = false
        latest = frame
        sourceIsSimulated = Self.isSynthetic(frame.source) || serverStatus?.sourceState == "synthetic"
            || Self.isSynthetic(serverStatus?.source)
        connectionState = .live
        statusMessage = sourceIsSimulated
            ? "Connected — the server is sending simulated data."
            : "Receiving server data. Sensor estimates are unverified."
        if lastHistoryTime.map({ now.timeIntervalSince($0) >= 0.5 }) ?? true {
            history.append(SignalSample(time: now, rssi: frame.meanRSSI, motion: frame.features?.motionBandPower))
            if history.count > 120 { history.removeFirst(history.count - 120) }
            lastHistoryTime = now
        }
    }

    private func clearCurrentData(stale: Bool, message: String) {
        latest = nil
        isStale = stale
        connectionState = stale ? .reconnecting : .connecting
        statusMessage = message
    }

    private func stop(error: Error) {
        running = false
        socket?.cancel(with: .goingAway, reason: nil)
        session?.invalidateAndCancel()
        statusTask?.cancel()
        freshnessTask?.cancel()
        latest = nil
        isStale = lastUpdated != nil
        connectionState = .offline
        statusMessage = error.localizedDescription
    }

    nonisolated static func isSynthetic(_ source: String?) -> Bool {
        guard let label = source?.lowercased() else { return false }
        return label.contains("simulat") || label.contains("synthetic")
            || label.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0 == "demo" || $0 == "test" })
    }

    private func request(_ path: String, base: URL, token: String) -> URLRequest {
        let endpoint = path.split(separator: "/").reduce(base) { url, component in
            url.appendingPathComponent(String(component), isDirectory: false)
        }
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return request
    }

    private func get<T: Decodable>(_ path: String, base: URL, token: String, session: URLSession) async throws -> T {
        let (bytes, response) = try await session.bytes(for: request(path, base: base, token: token))
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw ClientError.response }
        guard (200...299).contains(http.statusCode) else { throw ClientError.http(http.statusCode) }
        guard response.expectedContentLength <= Int64(maximumPayloadBytes) else { throw ClientError.oversized }
        var data = Data()
        for try await byte in bytes {
            guard data.count < maximumPayloadBytes else { throw ClientError.oversized }
            data.append(byte)
        }
        do { return try decoder.decode(T.self, from: data) }
        catch { throw ClientError.response }
    }

    private func friendly(_ error: Error) -> String {
        if let known = error as? ClientError { return known.localizedDescription }
        return "Cannot reach RuView. Check the server address, its firewall, and your Wi-Fi connection. Reconnecting…"
    }
}
