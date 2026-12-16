import Foundation
import Supabase

/// A property value: only text from a fixed list, true or false, or a small whole number ever leaves the phone.
/// The server keeps a value only when it is on its allow-list (PRD Analytics, K6).
enum AnalyticsValue: Codable, Sendable, Equatable, ExpressibleByStringLiteral, ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral {
    case string(String)
    case bool(Bool)
    case int(Int)

    init(stringLiteral value: String) { self = .string(value) }
    init(booleanLiteral value: Bool) { self = .bool(value) }
    init(integerLiteral value: Int) { self = .int(value) }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let i = try? c.decode(Int.self) { self = .int(i) }
        else { self = .string(try c.decode(String.self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .bool(let b): try c.encode(b)
        case .int(let i): try c.encode(i)
        }
    }
}

/// Our own usage events, sent to our own Supabase (no third-party SDK). `Analytics.track(.screenViewed, ["screen": "dashboard"])`.
/// Never throws and never shows anything: a failed send just waits for the next one.
enum Analytics {
    static let enabledKey = "analyticsEnabled"
    private static let installKey = "analyticsInstallId"

    /// The switch in Profil. On by default.
    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// A random id made once per install. It is not tied to the person by itself.
    static var installId: UUID {
        if let s = UserDefaults.standard.string(forKey: installKey), let id = UUID(uuidString: s) { return id }
        let id = UUID()
        UserDefaults.standard.set(id.uuidString, forKey: installKey)
        return id
    }

    /// When the process started, for the cold-start timing.
    static let launchedAt = Date()

    static func track(_ event: AnalyticsEvent, _ props: [String: AnalyticsValue] = [:]) {
        guard isEnabled else { return }
        let record = AnalyticsRecord(name: event.rawValue, ts: Date().timeIntervalSince1970, sid: AnalyticsSession.id.uuidString, props: props)
        Task { await AnalyticsQueue.shared.add(record) }
    }

    /// Sends what is waiting now (the app goes to the background).
    static func flushNow() {
        Task { await AnalyticsQueue.shared.flush() }
    }

    /// "Turn off": stops sending and removes what this phone and this account already sent.
    static func turnOff() {
        isEnabled = false
        Task { await AnalyticsQueue.shared.clearAndForget() }
    }

    static func turnOn() {
        isEnabled = true
        Task { await AnalyticsQueue.shared.checkServerSwitch() }
    }

    nonisolated(unsafe) private static var lastActive: Date?
    nonisolated(unsafe) private static var started = false

    /// App lifecycle: first-open, cold launch, a return after 30 minutes away, and sending when the app leaves the screen.
    static func scenePhaseChanged(active: Bool) {
        guard active else { flushNow(); return }
        if !started {
            started = true
            if !UserDefaults.standard.bool(forKey: "analyticsFirstOpenSent") {
                UserDefaults.standard.set(true, forKey: "analyticsFirstOpenSent")
                track(.installFirstOpen)
            }
            track(.appOpen, ["launch": "cold"])
            Task { await AnalyticsQueue.shared.checkServerSwitch() }
        } else if let last = lastActive, Date().timeIntervalSince(last) > 30 * 60 {
            track(.appOpen, ["launch": "resume"])
        }
        lastActive = Date()
    }

    /// How the next saved transaction was entered ("manual" when nothing set it); set around a draft save.
    nonisolated(unsafe) static var way: String?

    static func wayName(_ source: Draft.Source) -> String {
        switch source {
        case .typed: "type"
        case .voice: "voice"
        case .siri: "siri"
        case .share: "share"
        case .notification: "notification"
        case .photo: "photo"
        }
    }

    static func walletKind(_ type: Account.AccountType) -> AnalyticsValue {
        switch type {
        case .cash: "cash"
        case .bank: "bank"
        case .ewallet: "ewallet"
        case .credit: "credit"
        case .investment: "investment"
        }
    }

    nonisolated(unsafe) private static var coldStartSent = false

    /// Time from process start to the first Beranda, once per launch.
    static func coldStartOnce() {
        guard !coldStartSent else { return }
        coldStartSent = true
        track(.perfMetric, ["metric": "cold_start", "ms": .int(ms(since: launchedAt))])
    }

    /// Milliseconds since `start`, rounded to 10 and capped, for `perf_metric`.
    static func ms(since start: Date) -> Int {
        min(max(Int((Date().timeIntervalSince(start) * 1000 / 10).rounded()) * 10, 0), 120_000)
    }
}

enum AnalyticsSession {
    /// One per app launch.
    static let id = UUID()
}

struct AnalyticsRecord: Codable, Sendable {
    let name: String
    let ts: Double
    let sid: String
    let props: [String: AnalyticsValue]
}

private struct AnalyticsMeta: Encodable, Sendable {
    let app_version: String
    let build: String
    let os_major: Int
    let locale: String
}

private struct AnalyticsParams: Encodable, Sendable {
    let p_install: String
    let p_events: [AnalyticsRecord]
    let p_meta: AnalyticsMeta
}

private struct ForgetParams: Encodable, Sendable {
    let p_install: String
}

actor AnalyticsQueue {
    static let shared = AnalyticsQueue()

    private var pending: [AnalyticsRecord] = []
    private var timer: Task<Void, Never>?
    private var flushing = false
    /// The server can pause collection; unknown until asked, and kept true when it cannot be asked.
    private var serverCollecting = true
    private var loaded = false

    private let batch = 50
    private let cap = 500
    private let delay: Duration = .seconds(20)

    private var file: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("analytics-queue.json")
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([AnalyticsRecord].self, from: data) {
            pending = saved
        }
    }

    private func persist() {
        if pending.isEmpty { try? FileManager.default.removeItem(at: file); return }
        if let data = try? JSONEncoder().encode(pending) { try? data.write(to: file, options: .atomic) }
    }

    func add(_ record: AnalyticsRecord) {
        loadIfNeeded()
        guard Analytics.isEnabled, serverCollecting else { return }
        pending.append(record)
        if pending.count > cap { pending.removeFirst(pending.count - cap) }
        if pending.count >= batch { Task { await flush() }; return }
        if timer == nil {
            timer = Task { [delay] in
                try? await Task.sleep(for: delay)
                await self.flush()
            }
        }
    }

    func flush() async {
        loadIfNeeded()
        timer?.cancel(); timer = nil
        guard Analytics.isEnabled, serverCollecting, !flushing, !pending.isEmpty else { persist(); return }
        flushing = true
        defer { flushing = false }
        let sending = Array(pending.prefix(batch))
        let info = Bundle.main.infoDictionary
        let params = AnalyticsParams(
            p_install: Analytics.installId.uuidString, p_events: sending,
            p_meta: AnalyticsMeta(app_version: info?["CFBundleShortVersionString"] as? String ?? "",
                                  build: info?["CFBundleVersion"] as? String ?? "",
                                  os_major: ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
                                  locale: UserDefaults.standard.string(forKey: "appLanguage") == "en" ? "en" : "id"))
        do {
            try await SupabaseSDK.client.rpc("log_analytics", params: params).execute()
            pending.removeFirst(min(sending.count, pending.count))
        } catch {
            // waits for the next flush; stale events fall off the end of the queue
        }
        persist()
        if !pending.isEmpty, timer == nil {
            timer = Task { [delay] in
                try? await Task.sleep(for: delay)
                await self.flush()
            }
        }
    }

    /// Asks the server whether collection is on; called at launch.
    func checkServerSwitch() async {
        if let on: Bool = try? await SupabaseSDK.client.rpc("analytics_collecting").execute().value { serverCollecting = on }
    }

    func clearAndForget() async {
        pending.removeAll()
        timer?.cancel(); timer = nil
        persist()
        _ = try? await SupabaseSDK.client.rpc("analytics_forget", params: ForgetParams(p_install: Analytics.installId.uuidString)).execute()
    }
}

import SwiftUI

extension View {
    /// `screen_viewed` each time this screen appears.
    func trackScreen(_ name: String) -> some View {
        onAppear {
            Analytics.track(.screenViewed, ["screen": .string(name)])
            if name == "dashboard" { Analytics.coldStartOnce() }
        }
    }
}
