import PhotosUI
import SwiftUI

/// Smart Tracker on Beranda (design 1a): a sparkle button with the number of drafts that opens a floating
/// bar over the tab bar: one sentence, microphone, and the "Konfirmasi transaksi" tray.
struct SmartTrackerHomeOverlay: View {
    let userId: String
    /// Nothing recorded yet (design 3a): the button pulses and a tip points at it.
    var isFresh = false
    var onOpenQueue: () -> Void
    @ObservedObject private var store = DraftStore.shared
    /// The tip over the button is shown until the button is first tapped, then never again.
    @AppStorage("smartTrackerTipSeen") private var tipSeen = false
    @State private var isOpen = false
    @State private var text = ""
    @State private var showsVoice = false
    @State private var showsCamera = false
    @State private var showsLibrary = false
    @State private var plusReason: PlusReason?
@State private var afterOffer: QuickInput?
    @ObservedObject private var plus = PlusStore.shared
    @State private var pickedPhoto: PhotosPickerItem?
    /// The picture being read, shown small in the bar. Memory only; dropped when reading ends.
    @State private var thumbnail: UIImage?
    @State private var notice: ImageNotice?
    @State private var result: QuickInput?
    /// Rows read from a long history, waiting for "Mengerti" on the warning card.
    @State private var pendingResult: QuickInput?
    /// "Ulang": the sentence is back in the bar, waiting to be retyped.
    @State private var retryHint = false
    @State private var isThinking = false
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            if isOpen { Color.black.opacity(0.001).ignoresSafeArea().onTapGesture { close() } }
            if isFresh && !tipSeen { tip }
            draftFab
            fab
            bar
        }
        // fill the screen so the button and bar sit at the bottom; empty areas let touches through
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(.settle(0.42), value: isOpen)
        .onReceive(NotificationCenter.default.publisher(for: .openSmartTrackerBar)) { _ in open() }
        .onAppear {
            if SmartButtonGate.shared.opensBarOnShow {
                SmartButtonGate.shared.opensBarOnShow = false
                open()
            }
        }
        .fullScreenCover(isPresented: $showsCamera) { CameraPicker { read(imageData: $0) }.ignoresSafeArea() }
        .plusOffer($plusReason)
        .onChange(of: plusReason) { _, new in
            // the draft to fill in by hand opens once the Plus offer is closed
            guard new == nil, let input = afterOffer else { return }
            afterOffer = nil
            present(input)
        }
        .photosPicker(isPresented: $showsLibrary, selection: $pickedPhoto, matching: .images)
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            pickedPhoto = nil
            Task { if let data = try? await item.loadTransferable(type: Data.self) { read(imageData: data) } }
        }
        .sheet(isPresented: $showsVoice) {
            VoiceCaptureView(onFinish: { spoken in submit(spoken, source: .voice) },
                             onKeyboard: { showsVoice = false; isOpen = true; focused = true })
        }
        .sheet(item: $result, onDismiss: { store.pruneImages(after: 65) }) { input in
            QuickResultSheet(sentence: input.sentence, source: input.source, drafts: input.drafts, userId: userId,
                             onSaved: { ToastCenter.shared.show($0) }, onSaveLater: { store.add($0) },
                             onRedo: { sentence in
                                 text = sentence
                                 retryHint = true
                                 isOpen = true
                                 focused = true
                             })
        }
        .task {
            await NotificationManager.shared.requestPermissionIfNeeded()
            await store.refreshReferenceData(userId: userId)
        }
        .trackScreen("smart_tracker")
    }

    /// Every reading goes straight to Draf with a toast; the quick result sheet no longer opens.
    private func present(_ input: QuickInput) {
        // the words stay with the draft so Draf can show them and read them again with AI (a photo has no words)
        let words = input.sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        store.add(input.drafts.map { var d = $0; if d.rawText == nil, input.source != .photo, !words.isEmpty { d.rawText = words }; return d })
        Haptics.add()
        ToastCenter.shared.show(L("%lld draf masuk ke Draf", input.drafts.count))
    }

    /// Distance from the screen bottom to the buttons. The tab bar floats higher on phones with a home indicator; with
    /// none (iPhone SE) it sits lower, so the buttons stay clear of it with the same gap.
    private static var floorGap: CGFloat {
        let safe = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first?.keyWindow?.safeAreaInsets.bottom ?? 0
        return safe > 0 ? 62 : 94
    }

    // MARK: Button and bar

    private var fab: some View {
        Button { open() } label: {
            Image(systemName: "sparkles")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(Color.stGreen, in: Circle())
                .shadow(color: Color.stGreen.opacity(0.35), radius: 10, y: 8)
                .background { if isFresh && !isOpen { STPulse(color: .stGreen) } }
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(L("Catat cepat"))
        .accessibilityIdentifier("smartTrackerFab")
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 20)
        .padding(.bottom, Self.floorGap)
        .opacity(isOpen ? 0 : 1)
        .scaleEffect(isOpen ? 0.6 : 1)
        .allowsHitTesting(!isOpen)
    }

    /// The Draf button stacked on the sparkle button: it rises out from behind it when drafts land and sinks back when none are left.
    private var draftFab: some View {
        ZStack {
            if !store.drafts.isEmpty && !isOpen {
                DraftFab(count: store.drafts.count, action: onOpenQueue)
                    .transition(DraftFab.emerge)
            }
        }
        .animation(.spring(duration: 0.9, bounce: 0.25), value: store.drafts.isEmpty)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 20)
        .padding(.bottom, Self.floorGap + 56 + 12)
    }

    /// The speech bubble over the button in the empty Beranda (design 3a).
    private var tip: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("Catat pakai satu kalimat")).font(.app(15, weight: .semibold))
            Text(L("Ketuk ✦ lalu tulis “kopi 25rb gopay”. Sakuu yang menyusun transaksinya."))
                .font(.app(13)).lineSpacing(2).opacity(0.75)
        }
        .foregroundStyle(Color.stInkText)
        .padding(.horizontal, 16).padding(.vertical, 14).frame(width: 240, alignment: .leading)
        .background(Color.stInk, in: RoundedRectangle(cornerRadius: 18))
        .overlay(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 2).fill(Color.stInk).frame(width: 12, height: 12)
                .rotationEffect(.degrees(45)).offset(x: -22, y: 5)
        }
        .stFloat()
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 20).padding(.bottom, Self.floorGap + 56 + 14)
        .opacity(isOpen ? 0 : 1)
        .scaleEffect(isOpen ? 0.94 : 1, anchor: .bottomTrailing)
        .allowsHitTesting(false)
        .stEnter(2)
    }

    private var bar: some View {
        HStack(spacing: 6) {
            Button { close() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.appText)
                    .frame(width: 50, height: 50)
            }
            .accessibilityLabel(L("Tutup"))
            HStack(spacing: 8) {
                Image(systemName: "sparkles").font(.system(size: 16)).foregroundStyle(Color.stGreen)
                if isThinking {
                    if let thumbnail {
                        Image(uiImage: thumbnail).resizable().scaledToFill().frame(width: 38, height: 38)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                            .padding(.leading, -9)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Membaca gambar…").font(.app(15, weight: .medium)).foregroundStyle(Color.stGreen)
                            Text("Gambar tidak disimpan").font(.app(12)).foregroundStyle(Color.appTextSecondary).lineLimit(1)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(text).font(.app(15)).foregroundStyle(Color.appTextSecondary).lineLimit(1)
                            Text("Tunggu sebentar…").font(.app(12, weight: .medium)).foregroundStyle(Color.stGreen).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                } else if let notice {
                    if case .tooLong(let shown, let total) = notice {
                        // while the warning is up the bar keeps its reading look, with how far it got
                        if let thumbnail {
                            Image(uiImage: thumbnail).resizable().scaledToFill().frame(width: 38, height: 38)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                                .padding(.leading, -9)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Membaca gambar…").font(.app(15, weight: .medium)).foregroundStyle(Color.stGreen)
                            Text(L("%lld dari %lld baris", shown, total)).font(.app(12)).foregroundStyle(Color.appTextSecondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        ProgressView().frame(width: 40, height: 40)
                    } else {
                        if let thumbnail {
                            Image(uiImage: thumbnail).resizable().scaledToFill().frame(width: 38, height: 38)
                                .clipShape(RoundedRectangle(cornerRadius: 10)).opacity(0.5).padding(.leading, -9)
                        } else {
                            Image(systemName: "camera.slash").font(.system(size: 19)).foregroundStyle(Color.appTextSecondary)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(notice == .unreadable ? "Belum ada hasil" : "Kamera belum diizinkan")
                                .font(.app(15, weight: .medium)).foregroundStyle(Color.appTextSecondary).lineLimit(1)
                            Text(notice == .unreadable ? "Tidak ada yang tersimpan" : "Ubah di Pengaturan iPhone")
                                .font(.app(12)).foregroundStyle(Color.appTextSecondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        // with the camera off, voice is still a way to record (design 4)
                        if notice == .cameraOff {
                            Button { startVoice() } label: {
                                Image(systemName: "mic").font(.system(size: 19)).foregroundStyle(Color.appText)
                                    .frame(width: 40, height: 40)
                                    .background(Color.stRaised, in: Circle())
                                    .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                            }
                            .accessibilityLabel(L("Catat dengan suara"))
                        }
                    }
                } else {
                    TextField(L("kopi 25rb gopay"), text: $text)
                        .font(.app(16))
                        .focused($focused)
                        .submitLabel(.send)
                        .onSubmit { submit(text, source: .typed) }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: text) { retryHint = false }
                }
                if isThinking {
                    ProgressView().frame(width: 40, height: 40)
                } else if notice != nil {
                    EmptyView()
                } else if text.trimmingCharacters(in: .whitespaces).isEmpty {
                    Menu {
                        Button { startImage(camera: true) } label: { Label("Kamera", systemImage: "camera") }
                        Button { startImage(camera: false) } label: { Label("Galeri", systemImage: "photo.on.rectangle") }
                    } label: {
                        Image(systemName: "photo").font(.system(size: 18)).foregroundStyle(Color.appText)
                            .frame(width: 40, height: 40)
                            .background(Color.stRaised, in: Circle())
                            .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                            // a Plus feature stays visible, with a small green dot instead of a lock (design 7a)
                            .overlay(alignment: .topTrailing) {
                                if !plus.isPlus { Circle().fill(Color.appPrimary).frame(width: 9, height: 9).offset(x: -2, y: 2) }
                            }
                    }
                    .accessibilityLabel(L("Catat dari gambar"))
                    Button { startVoice() } label: {
                        Image(systemName: "mic").font(.system(size: 19)).foregroundStyle(Color.appText)
                            .frame(width: 40, height: 40)
                            .background(Color.stRaised, in: Circle())
                            .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                    }
                    .accessibilityLabel(L("Catat dengan suara"))
                } else {
                    Button { submit(text, source: .typed) } label: {
                        Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 40, height: 40).background(Color.stGreen, in: Circle())
                    }
                    .accessibilityLabel(L("Buat draf"))
                }
            }
            .padding(.leading, 14).padding(.trailing, 5).frame(height: 50)
            .background(Color.stChip, in: Capsule())
        }
        .padding(.horizontal, 7).frame(height: 64)
        .background(Color.stBar.opacity(0.97), in: Capsule())
        .overlay(Capsule().strokeBorder(retryHint ? Color.stGreen : Color.primary.opacity(0.06), lineWidth: retryHint ? 1.5 : 1))
        .overlay(alignment: .topLeading) {
            if retryHint {
                Text("Ketik ulang kalimatmu, lalu kirim").font(.app(13)).foregroundStyle(Color.appTextSecondary)
                    .padding(.leading, 8).offset(y: -26)
            }
        }
        .shadow(color: .black.opacity(0.1), radius: 14, y: 4)
        .overlay(alignment: .bottom) {
            if let notice { noticeCard(notice).offset(y: -78).transition(.opacity.combined(with: .offset(y: 8))) }
        }
        .animation(.settle(0.3), value: notice)
        .padding(.horizontal, 20)
        // sits exactly over the system tab bar, which it replaces while open
        // over the tab bar while it rests; a little above the keyboard while typing
        .offset(y: isOpen ? (focused ? -10 : 12) : 90)
        .opacity(isOpen ? 1 : 0)
        .allowsHitTesting(isOpen)
    }

    /// What went wrong with a picture, above the bar with the next step.
    private func noticeCard(_ n: ImageNotice) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: n.icon).font(.system(size: 19))
                    .foregroundStyle(n.isWarning ? Color.stWarn : Color.appTextSecondary).frame(width: 22)
                Text(L(n.message)).font(.app(15)).lineSpacing(2)
                    .foregroundStyle(n.isWarning ? Color.stWarn : Color.appBody)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Button { primary(n) } label: {
                    Text(L(n.primaryTitle)).font(.app(15, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(height: 36).background(Color.stGreen, in: Capsule())
                }
                Button { secondary(n) } label: {
                    Text(L(n.secondaryTitle)).font(.app(15, weight: .medium)).foregroundStyle(Color.appText)
                        .padding(.horizontal, 16).frame(height: 36)
                        .overlay(Capsule().strokeBorder(Color(light: 0xD2D2D7, dark: 0x48484A), lineWidth: 1))
                }
            }
            .padding(.leading, 34)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.stBar, in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.1), radius: 14, y: 4)
    }

    /// The green button on a picture notice.
    private func primary(_ n: ImageNotice) {
        notice = nil
        thumbnail = nil
        switch n {
        case .unreadable: startImage(camera: true)
        case .cameraOff: startImage(camera: false)
        case .tooLong: openPendingResult()
        }
    }

    /// The quiet button on a picture notice.
    private func secondary(_ n: ImageNotice) {
        notice = nil
        thumbnail = nil
        switch n {
        case .unreadable, .cameraOff: focused = true
        case .tooLong: startImage(camera: false)
        }
    }

    // MARK: Actions

    private func open() {
        guard WorkspaceStore.shared.allowsWriting() else { return }
        tipSeen = true
        isOpen = true
        focused = true
    }

    private func close() {
        notice = nil
        thumbnail = nil
        retryHint = false
        focused = false
        isOpen = false
        // BUG-32: reopening starts on an empty form, never with the last sentence still in it.
        text = ""
        pendingResult = nil
    }

    /// "Mengerti" on the too-long warning: the rows that were read open as usual (design 4).
    private func openPendingResult() {
        let pending = pendingResult
        thumbnail = nil
        close()
        if let pending { present(pending) }
    }

    private func startVoice() {
        Analytics.track(.smartInputStarted, ["way": "voice"])
        tipSeen = true
        focused = false
        showsVoice = true
    }

    /// Camera or gallery; the picture is read on the device.
    private func startImage(camera: Bool) {
        tipSeen = true
        // Reading a photo is a Saku Plus feature (US9).
        guard plus.isPlus else { plusReason = .receiptPhoto; return }
        guard !camera || CameraPicker.isAllowed else {
            notice = .cameraOff
            return
        }
        focused = false
        Analytics.track(.smartInputStarted, ["way": "photo"])
        if camera { showsCamera = true } else { showsLibrary = true }
    }

    /// Reads the picture on the device, then lands in the same result sheet as a sentence. The picture is kept on the phone with its drafts.
    private func read(imageData data: Data) {
        text = ""
        focused = false
        notice = nil
        thumbnail = ImageReader.downscaled(data, maxSide: 120).map { UIImage(cgImage: $0) }
        isThinking = true
        Task {
            let lines = ImageReader.downscaled(data) == nil ? [] : await ImageReader.lines(in: ImageReader.downscaled(data)!)
            var outOfQuota = false
            var reading = ImageParser.parse(lines: lines, context: store.context)
            for i in reading.drafts.indices { reading.drafts[i].reader = .rules }
            // AI first, with only the text from the picture; a bank history too long for one screenshot stays with the rules
            if !reading.truncated, !lines.isEmpty, RemoteSmartParser.isAvailable {
                switch await store.aiRead(lines.joined(separator: "\n"), source: .photo) {
                case .drafts(let remote): reading.drafts = remote
                case .outOfQuota:
                    // the AI help is used up: the rules' reading stays, or an empty draft to fill in by hand
                    outOfQuota = true
                    if reading.drafts.isEmpty {
                        var manual = Draft()
                        manual.source = .photo
                        manual.note = RemoteSmartParser.outOfQuotaNote
                        reading.drafts = [manual]
                    }
                    DraftStore.markFallback(&reading.drafts, .quota)
                case .unavailable(let why): DraftStore.markFallback(&reading.drafts, why)
                }
            }
            // the text read from the picture stays with each draft (the picture itself is dropped), so AI can read it again later
            if !reading.truncated, !lines.isEmpty {
                let words = lines.joined(separator: "\n")
                for i in reading.drafts.indices { reading.drafts[i].rawText = words }
            }
            // the picture stays on the phone too, so the draft card can open it again
            if let cg = ImageReader.downscaled(data), let imageId = DraftImageStore.save(cg) {
                for i in reading.drafts.indices { reading.drafts[i].imageId = imageId }
            }
            isThinking = false
            guard !reading.drafts.isEmpty else {
                notice = .unreadable
                return
            }
            if reading.truncated {
                // "Mutasi terlalu panjang": a warning card first, the rows open on "Mengerti" (design 4)
                pendingResult = QuickInput(sentence: "", source: .photo, drafts: reading.drafts)
                notice = .tooLong(shown: reading.drafts.count, total: reading.totalRows)
                return
            }
            thumbnail = nil
            close()
            let input = QuickInput(sentence: "", source: .photo, drafts: reading.drafts)
            if outOfQuota { afterOffer = input; plusReason = .aiHelp } else { present(input) }
        }
    }

    /// Every sentence ends in the quick result sheet: one transaction, several, or one that could not be read.
    private func submit(_ raw: String, source: Draft.Source) {
        let sentence = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sentence.isEmpty else { return }
        if source == .typed { Analytics.track(.smartInputStarted, ["way": "type"]) }
        text = sentence
        retryHint = false
        focused = false
        Haptics.add()
        isThinking = true
        Task {
            var final = SmartTrackerHomeOverlay.parse(sentence, source: source, store: store)
            for i in final.indices { final[i].reader = .rules }
            var outOfQuota = false
            // AI first (4 s at most); the rules' reading is the fallback and says so
            if RemoteSmartParser.isAvailable {
                switch await store.aiRead(sentence, source: source) {
                case .drafts(let remote): final = remote
                case .outOfQuota:
                    outOfQuota = true
                    if final.count == 1, final[0].isUnreadable || final[0].amount == nil { final[0].note = RemoteSmartParser.outOfQuotaNote }
                    DraftStore.markFallback(&final, .quota)
                case .unavailable(let why): DraftStore.markFallback(&final, why)
                }
            }
            isThinking = false
            text = ""
            guard !final.isEmpty else { return }
            close()
            let input = QuickInput(sentence: sentence, source: source, drafts: final)
            if outOfQuota { afterOffer = input; plusReason = .aiHelp } else { present(input) }
        }
    }

    private static func parse(_ text: String, source: Draft.Source, store: DraftStore) -> [Draft] {
        SmartParser.parse(text, source: source, context: store.context)
    }
}

/// A picture that could not be used, with what to do next.
enum ImageNotice: Equatable {
    case unreadable, cameraOff
    /// A bank history with more rows than `ImageParser.limit` (design "Mutasi terlalu panjang").
    case tooLong(shown: Int, total: Int)

    var icon: String {
        switch self {
        case .unreadable: "photo.badge.exclamationmark"
        case .cameraOff: "camera.fill"
        case .tooLong: "info.circle"
        }
    }
    var message: String {
        switch self {
        case .unreadable: "Gambarnya tidak terbaca. Coba foto ulang atau pilih gambar yang lebih jelas."
        case .cameraOff: "Sakuu belum boleh memakai kamera. Kamu masih bisa pilih gambar dari Galeri atau ketik transaksinya."
        case .tooLong(let shown, _): L("Hanya %lld transaksi pertama yang dibaca, bagi screenshot-nya.", shown)
        }
    }
    var primaryTitle: String {
        switch self {
        case .unreadable: "Foto ulang"
        case .cameraOff: "Pilih dari galeri"
        case .tooLong: "Mengerti"
        }
    }
    var secondaryTitle: String {
        if case .tooLong = self { return L("Pilih gambar lain") }
        return "Ketik saja"
    }
    /// The too-long warning is a note, not a failure: amber instead of the quiet grey.
    var isWarning: Bool { if case .tooLong = self { return true }; return false }
}

/// What the quick result sheet shows: the sentence and the drafts read from it.
struct QuickInput: Identifiable {
    let id = UUID()
    let sentence: String
    let source: Draft.Source
    let drafts: [Draft]
}

extension Notification.Name {
    /// Asks the Beranda button to open the Catat cepat bar ("Catat sekarang" in an empty Konfirmasi transaksi).
    static let openSmartTrackerBar = Notification.Name("openSmartTrackerBar")
}

/// Pages that cover the bottom of the screen (Konfirmasi transaksi, its sheets, Smart Tracker settings) hide the
/// floating sparkle button while they are open, so it never sits on top of their buttons.
@MainActor
final class SmartButtonGate: ObservableObject {
    static let shared = SmartButtonGate()
    @Published private(set) var hiders = 0
    /// Set by "Buka Smart Tracker" on an empty queue: the bar opens as soon as the button is back on Beranda.
    var opensBarOnShow = false
    func hide() { hiders += 1 }
    func show() { hiders = max(0, hiders - 1) }
}

/// Shows its content only while no page hides the button. It watches the gate itself, so the screen that holds it is
/// not re-evaluated each time a page opens or closes.
struct SmartButtonGated<Content: View>: View {
    @ObservedObject private var gate = SmartButtonGate.shared
    @ViewBuilder let content: () -> Content

    var body: some View {
        if gate.hiders == 0 { content() }
    }
}

/// One page's hold on the button. Idempotent, so releasing early (when the pop begins) and again when the page is
/// gone does not count twice.
@MainActor
final class SmartButtonHold {
    private var holding = false
    func hold() { guard !holding else { return }; holding = true; SmartButtonGate.shared.hide() }
    func release() { guard holding else { return }; holding = false; SmartButtonGate.shared.show() }
}

private struct HidesSmartButton: ViewModifier {
    @State private var hold = SmartButtonHold()

    func body(content: Content) -> some View {
        content
            .onAppear { hold.hold() }
            .onDisappear { hold.release() }
            // a pushed page lets go as soon as the pop begins, so the button comes back with the tab bar
            .background(PopWatcher(onPopBegins: { hold.release() }, onPopCancelled: { hold.hold() }))
    }
}

extension View {
    func hidesSmartButton() -> some View { modifier(HidesSmartButton()) }
}
