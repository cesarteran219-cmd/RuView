import SwiftUI
import Charts

@main
@MainActor
struct RuViewApp: App {
    @StateObject private var client = RuViewClient()
    @StateObject private var settings = ConnectionSettings()

    var body: some Scene {
        WindowGroup {
            RuViewHome()
                .environmentObject(client)
                .environmentObject(settings)
                .preferredColorScheme(.dark)
                .tint(Palette.mint)
        }
    }
}

private enum Palette {
    static let background = Color(red: 0.025, green: 0.045, blue: 0.065)
    static let panel = Color(red: 0.065, green: 0.09, blue: 0.115)
    static let mint = Color(red: 0.37, green: 0.95, blue: 0.76)
    static let blue = Color(red: 0.42, green: 0.70, blue: 1)
    static let amber = Color(red: 1, green: 0.76, blue: 0.38)
    static let secondary = Color(red: 0.61, green: 0.69, blue: 0.73)
}

@MainActor
struct RuViewHome: View {
    @EnvironmentObject private var client: RuViewClient
    @EnvironmentObject private var settings: ConnectionSettings
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = 0
    @State private var demo = false
    @State private var wantsConnection = false

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let frame = demo ? DemoData.frame(at: context.date) : client.latest
                    ScrollView {
                        VStack(spacing: 20) {
                            heading
                            sourceBanner
                            if let frame {
                                overview(frame)
                                metricGrid(frame)
                                sensorCard(frame)
                            } else {
                                emptyState
                            }
                            if !demo && (client.connectionState == .live || client.connectionState == .reconnecting) {
                                Button("Disconnect") {
                                    wantsConnection = false
                                    client.disconnect()
                                }
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Palette.secondary)
                                .padding(.top, 4)
                            }
                        }
                        .padding(20)
                        .frame(maxWidth: 700)
                        .frame(maxWidth: .infinity)
                    }
                    .background(Palette.background)
                }
                .toolbar(.hidden, for: .navigationBar)
            }
            .tabItem { Label("Overview", systemImage: "wave.3.right") }
            .tag(0)

            NavigationStack {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let samples = demo ? DemoData.history(at: context.date) : client.history
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Text("Signal history")
                                .font(.largeTitle.bold())
                            Text("A closer look at your current session.")
                                .foregroundStyle(Palette.secondary)
                            sourceBanner
                            signalChart(samples, motion: false)
                            signalChart(samples, motion: true)
                            Text(demo ? "Every reading in this preview is generated on this iPhone." : "History stays in memory for this session. Missing readings are left blank.")
                                .font(.footnote)
                                .foregroundStyle(Palette.secondary)
                        }
                        .padding(20)
                        .frame(maxWidth: 700)
                        .frame(maxWidth: .infinity)
                    }
                    .background(Palette.background)
                }
                .toolbar(.hidden, for: .navigationBar)
            }
            .tabItem { Label("Signal", systemImage: "chart.xyaxis.line") }
            .tag(1)

            NavigationStack {
                SetupView(demo: demo, onConnect: connect, onDemo: enterDemo, onDisconnect: {
                    wantsConnection = false
                    demo = false
                    client.disconnect()
                })
            }
            .tabItem { Label("Setup", systemImage: "slider.horizontal.3") }
            .tag(2)
        }
        .task {
            if !settings.serverURL.isEmpty {
                wantsConnection = true
                await client.connect(baseURL: settings.serverURL, token: settings.token)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                client.disconnect()
            } else if phase == .active && wantsConnection && !demo {
                Task { await client.connect(baseURL: settings.serverURL, token: settings.token) }
            }
        }
    }

    private var heading: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("RUVIEW")
                    .font(.caption.weight(.bold))
                    .tracking(4)
                    .foregroundStyle(Palette.mint)
                Text("Your space, sensed.")
                    .font(.title2.bold())
            }
            Spacer()
            Image(systemName: "wave.3.right.circle.fill")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Palette.mint)
                .accessibilityHidden(true)
        }
        .padding(.top, 8)
    }

    private var sourceBanner: some View {
        let synthetic = demo || client.sourceIsSimulated
        let color = synthetic ? Palette.amber : (client.latest != nil ? Palette.mint : Palette.secondary)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: synthetic ? "sparkles" : (client.latest == nil ? "wifi.slash" : "antenna.radiowaves.left.and.right"))
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(demo ? "DEMO · SIMULATED DATA" : synthetic ? "SERVER · SIMULATED DATA" : client.latest != nil ? "SERVER CONNECTED" : client.connectionState == .connecting ? "CONNECTING" : client.connectionState == .reconnecting ? "RECONNECTING" : "NO LIVE DATA")
                    .font(.caption.weight(.bold))
                    .tracking(0.8)
                Text(demo ? "Preview only. These readings do not come from a sensor." : client.statusMessage)
                    .font(.caption)
                    .foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if demo {
                Button("Exit") { demo = false }
                    .font(.caption.weight(.semibold))
            }
        }
        .foregroundStyle(color)
        .padding(14)
        .background(color.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(color.opacity(0.18), lineWidth: 1))
    }

    private func overview(_ frame: SensingFrame) -> some View {
        VStack(spacing: 18) {
            HStack {
                eyebrow("SPACE ACTIVITY")
                Spacer()
                if let source = frame.source {
                    Text(source.uppercased()).font(.caption2.monospaced()).foregroundStyle(Palette.secondary)
                }
            }
            ZStack {
                ForEach(0..<3) { index in
                    Circle()
                        .stroke(Palette.mint.opacity(0.07 + Double(index) * 0.035), lineWidth: 1)
                        .frame(width: CGFloat(146 + index * 42), height: CGFloat(146 + index * 42))
                }
                Circle()
                    .fill(RadialGradient(colors: [Palette.mint.opacity(0.15), .clear], center: .center, startRadius: 0, endRadius: 105))
                    .frame(width: 220, height: 220)
                VStack(spacing: 7) {
                    Image(systemName: "person.2.wave.2")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(Palette.mint)
                    Text(frame.personCount.map(String.init) ?? "—")
                        .font(.system(size: 62, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.opacity)
                    Text("estimated people")
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondary)
                }
            }
            .frame(height: 235)
            .accessibilityElement(children: .combine)
            HStack(spacing: 8) {
                Circle().fill(frame.classification?.presence == true ? Palette.mint : Palette.secondary).frame(width: 6, height: 6)
                Text(presenceLabel(frame)).font(.subheadline.weight(.medium))
                Spacer()
                Text(frame.classification?.motionLevel?.capitalized ?? "Motion unavailable")
                    .font(.caption)
                    .foregroundStyle(Palette.secondary)
            }
            Text(demo || client.sourceIsSimulated ? "Illustrative readings · simulated input" : "Server estimates · accuracy depends on sensors and calibration")
                .font(.caption2)
                .foregroundStyle(Palette.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 24))
    }

    private func metricGrid(_ frame: SensingFrame) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            MetricTile(title: "Signal strength", value: format(frame.meanRSSI, digits: 0), unit: "dBm", icon: "wifi", color: Palette.mint)
            MetricTile(title: "Sensor nodes", value: String(frame.nodes.count), unit: "reporting", icon: "sensor.tag.radiowaves.forward", color: Palette.blue)
            MetricTile(title: "Breathing estimate", value: format(frame.breathingBPM, digits: 1), unit: "breaths/min", icon: "lungs", color: Palette.blue)
            MetricTile(title: "Heart rate estimate", value: format(frame.heartRateBPM, digits: 0), unit: "beats/min", icon: "heart", color: Palette.amber)
        }
        .overlay(alignment: .bottom) { EmptyView() }
    }

    private func sensorCard(_ frame: SensingFrame) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                eyebrow("SENSOR FEED")
                Spacer()
                if !demo, let date = client.lastUpdated {
                    Text(date, style: .time).font(.caption2.monospaced()).foregroundStyle(Palette.secondary)
                }
            }
            if frame.nodes.isEmpty {
                Text("The server has not reported any sensor nodes.")
                    .font(.subheadline).foregroundStyle(Palette.secondary)
            } else {
                ForEach(Array(frame.nodes.enumerated()), id: \.offset) { _, node in
                    HStack(spacing: 12) {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .foregroundStyle(Palette.mint)
                            .frame(width: 36, height: 36)
                            .background(Palette.mint.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Node \(node.nodeID)").font(.subheadline.weight(.semibold))
                            Text(demo ? "Demo sensor" : "Reported by your server")
                                .font(.caption).foregroundStyle(Palette.secondary)
                        }
                        Spacer()
                        Text("\(format(node.rssiDBM, digits: 0)) dBm")
                            .font(.subheadline.monospacedDigit()).foregroundStyle(Palette.secondary)
                    }
                }
            }
            Divider().overlay(Palette.secondary.opacity(0.2))
            Text("Breathing and heart rate are experimental estimates, not medical measurements.")
                .font(.caption).foregroundStyle(Palette.secondary)
        }
        .padding(20)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 20))
    }

    private var emptyState: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle().stroke(Palette.mint.opacity(0.12), lineWidth: 1).frame(width: 180, height: 180)
                Circle().stroke(Palette.mint.opacity(0.08), lineWidth: 1).frame(width: 230, height: 230)
                Image(systemName: "wave.3.right")
                    .font(.system(size: 58, weight: .ultraLight))
                    .foregroundStyle(Palette.mint)
            }
            .frame(height: 240)
            VStack(spacing: 10) {
                Text(client.isStale ? "Waiting for fresh data" : "Connect your space")
                    .font(.title2.bold())
                Text(client.isStale ? "The last sensor reading expired. RuView will show new readings when the feed resumes." : "Connect to a RuView server to see presence, motion, and signal readings on your iPhone.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button { selection = 2 } label: {
                Label("Set up server", systemImage: "arrow.right")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(15)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.background)
            .background(Palette.mint, in: RoundedRectangle(cornerRadius: 14))
            Button("Explore the demo") { enterDemo() }
                .font(.subheadline.weight(.semibold))
            Text("The demo works immediately. Live sensing needs a running server and compatible hardware.")
                .font(.caption)
                .foregroundStyle(Palette.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 24))
    }

    private func signalChart(_ samples: [SignalSample], motion: Bool) -> some View {
        let values = samples.filter { motion ? $0.motion != nil : $0.rssi != nil }
        return VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    eyebrow(motion ? "MOTION ENERGY" : "RECEIVED SIGNAL")
                    Text(motion ? "Motion over time" : "Wi-Fi signal strength")
                        .font(.headline)
                }
                Spacer()
                Image(systemName: motion ? "waveform.path" : "wifi")
                    .foregroundStyle(motion ? Palette.blue : Palette.mint)
            }
            if values.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "chart.xyaxis.line").font(.title2)
                    Text("Waiting for signal readings").font(.subheadline)
                }
                .foregroundStyle(Palette.secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 170)
            } else {
                Chart(values) { sample in
                    let value = motion ? sample.motion! : sample.rssi!
                    LineMark(x: .value("Time", sample.time), y: .value(motion ? "Motion" : "dBm", value))
                        .interpolationMethod(.linear)
                        .foregroundStyle(motion ? Palette.blue : Palette.mint)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) }
                .frame(height: 170)
                .accessibilityLabel(motion ? "Motion energy history" : "Signal strength history in decibels")
            }
        }
        .padding(20)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 20))
    }

    private func enterDemo() {
        wantsConnection = false
        client.disconnect()
        demo = true
        selection = 0
    }

    private func connect() {
        demo = false
        wantsConnection = true
        selection = 0
        Task { await client.connect(baseURL: settings.serverURL, token: settings.token) }
    }

    private func presenceLabel(_ frame: SensingFrame) -> String {
        guard let present = frame.classification?.presence else { return "Presence unavailable" }
        return present ? "Presence reported" : "No presence reported"
    }
}

private struct MetricTile: View {
    let title: String
    let value: String
    let unit: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(color)
            Text(title).font(.caption).foregroundStyle(Palette.secondary)
            Text(value).font(.system(size: 28, weight: .medium, design: .rounded)).monospacedDigit()
            Text(unit).font(.caption2).foregroundStyle(Palette.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private struct SetupView: View {
    @EnvironmentObject private var client: RuViewClient
    @EnvironmentObject private var settings: ConnectionSettings
    @State private var serverURL = ""
    @State private var token = ""
    @State private var message: String?
    @State private var forgetConfirmation = false
    let demo: Bool
    let onConnect: () -> Void
    let onDemo: () -> Void
    let onDisconnect: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Make the connection")
                    .font(.largeTitle.bold())
                Text("Your RuView server. Your sensor data.")
                    .foregroundStyle(Palette.secondary)

                VStack(alignment: .leading, spacing: 18) {
                    eyebrow("SERVER CONNECTION")
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Server address").font(.subheadline.weight(.medium))
                        TextField("http://ruview.local:3000", text: $serverURL)
                            .textContentType(.URL)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.subheadline.monospaced())
                            .padding(14)
                            .background(Palette.background, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityIdentifier("serverURL")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("API token").font(.subheadline.weight(.medium))
                        SecureField("Your RuView API token", text: $token)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.subheadline.monospaced())
                            .padding(14)
                            .background(Palette.background, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityIdentifier("apiToken")
                        Text("Stored securely in your iPhone Keychain for this server.")
                            .font(.caption).foregroundStyle(Palette.secondary)
                    }
                    if let message {
                        Label(message, systemImage: "exclamationmark.circle")
                            .font(.caption).foregroundStyle(Palette.amber)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let warning = settings.storageWarning {
                        Text(warning).font(.caption).foregroundStyle(Palette.amber)
                    }
                    Button {
                        do {
                            try settings.save(serverURL: serverURL, token: token)
                            serverURL = settings.serverURL
                            message = nil
                            onConnect()
                        } catch { message = error.localizedDescription }
                    } label: {
                        Label("Save & connect", systemImage: "link")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(15)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.background)
                    .background(Palette.mint, in: RoundedRectangle(cornerRadius: 14))
                    .disabled(serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(20)
                .background(Palette.panel, in: RoundedRectangle(cornerRadius: 22))

                VStack(alignment: .leading, spacing: 18) {
                    eyebrow("GET STARTED")
                    SetupStep(number: "1", title: "Start your server", detail: "Run RuView on your Mac, PC, or supported host. Use its local address, not localhost on this iPhone.")
                    SetupStep(number: "2", title: "Join the same Wi-Fi", detail: "Allow Local Network access when iOS asks. For a remote server, use a secure HTTPS address.")
                    SetupStep(number: "3", title: "Connect your feed", detail: "Enter the server address and RUVIEW_API_TOKEN. Your server must allow that hostname or IP address.")
                    Link(destination: URL(string: "https://github.com/cesarteran219-cmd/RuView/blob/iphone-app/ui/iphone/README.md")!) {
                        Label("Open the setup guide", systemImage: "arrow.up.right")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(20)
                .background(Palette.panel, in: RoundedRectangle(cornerRadius: 22))

                VStack(alignment: .leading, spacing: 12) {
                    eyebrow("EXPLORE FIRST")
                    Text("Try the interface with an offline demo. All demo readings are simulated and clearly labeled.")
                        .font(.subheadline).foregroundStyle(Palette.secondary)
                    Button(action: onDemo) {
                        Label(demo ? "Return to demo" : "Open demo", systemImage: "play.circle")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(20)
                .background(Palette.panel, in: RoundedRectangle(cornerRadius: 22))

                VStack(alignment: .leading, spacing: 12) {
                    Text("About RuView").font(.headline)
                    Text("An independent iPhone companion for the open-source RuView project. This app displays server readings; the iPhone does not capture Wi-Fi CSI or see through walls on its own.")
                        .font(.caption).foregroundStyle(Palette.secondary)
                    Text("Version 1.0 · iOS 16 or later")
                        .font(.caption2.monospaced()).foregroundStyle(Palette.secondary)
                    Link("Original project & MIT license", destination: URL(string: "https://github.com/ruvnet/RuView")!)
                        .font(.caption)
                    if !settings.serverURL.isEmpty {
                        Button("Forget this server", role: .destructive) { forgetConfirmation = true }
                            .font(.caption)
                            .padding(.top, 6)
                    }
                }
                .padding(4)
            }
            .padding(20)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.background)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            serverURL = settings.serverURL
            token = settings.token
        }
        .onChange(of: serverURL) { value in
            // Never carry one server's secret into a different address.
            let canonical = try? ConnectionSettings.canonicalURL(value).absoluteString
            if canonical != settings.serverURL { token = "" }
        }
        .confirmationDialog("Forget the saved server and its API token?", isPresented: $forgetConfirmation, titleVisibility: .visible) {
            Button("Forget server", role: .destructive) {
                do {
                    try settings.clear()
                    onDisconnect()
                    serverURL = ""
                    token = ""
                    message = nil
                } catch { message = error.localizedDescription }
            }
        }
    }
}

private struct SetupStep: View {
    let number: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(Palette.mint)
                .frame(width: 28, height: 28)
                .background(Palette.mint.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private func eyebrow(_ value: String) -> some View {
    Text(value).font(.caption2.weight(.bold)).tracking(1.7).foregroundStyle(Palette.secondary)
}

private func format(_ value: Double?, digits: Int) -> String {
    guard let value, value.isFinite else { return "—" }
    return String(format: "%.*f", digits, value)
}

enum DemoData {
    static func frame(at date: Date) -> SensingFrame {
        let t = date.timeIntervalSinceReferenceDate
        let object: [String: Any] = [
            "type": "sensing_update", "source": "simulated", "timestamp": t,
            "estimated_persons": 1,
            "nodes": [
                ["node_id": 1, "rssi_dbm": -49.0 + sin(t / 5) * 3, "position": [0.0, 0.0, 0.0], "amplitude": []],
                ["node_id": 2, "rssi_dbm": -58.0 + cos(t / 7) * 2, "position": [0.0, 0.0, 0.0], "amplitude": []]
            ],
            "features": ["mean_rssi": -53.0 + sin(t / 5) * 2, "motion_band_power": 0.22 + sin(t / 9) * 0.09],
            "classification": ["presence": true, "motion_level": "low", "confidence": 0.72],
            "vital_signs": ["breathing_rate_bpm": 15.0 + sin(t / 13), "heart_rate_bpm": 71.0 + sin(t / 11) * 3, "breathing_confidence": 0.7, "heartbeat_confidence": 0.6]
        ]
        // All keys and value types are static. This fixture is only used after an explicit demo action.
        let data = try! JSONSerialization.data(withJSONObject: object)
        return try! JSONDecoder().decode(SensingFrame.self, from: data)
    }

    static func history(at date: Date) -> [SignalSample] {
        (0..<45).map { index in
            let time = date.addingTimeInterval(Double(index - 44))
            let t = time.timeIntervalSinceReferenceDate
            return SignalSample(id: UUID(), time: time, rssi: -53 + sin(t / 5) * 2 + cos(t / 1.7), motion: 0.22 + sin(t / 9) * 0.09)
        }
    }
}
