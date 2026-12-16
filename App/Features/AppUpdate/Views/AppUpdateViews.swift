import SwiftUI

/// The notes of one build, in groups (Baru, Peningkatan, Perbaikan); an empty group is left out.
private struct ReleaseNotes: View {
    let release: AppRelease

    private func title(_ kind: AppRelease.Kind) -> String {
        switch kind {
        case .new: L("Baru")
        case .improved: L("Peningkatan")
        case .fixed: L("Perbaikan")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(AppRelease.Kind.allCases, id: \.self) { kind in
                let notes = release.notes(kind)
                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title(kind)).font(.app(13, weight: .semibold)).foregroundStyle(Color.appTextSecondary)
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.appPrimaryText)
                                    .frame(width: 18, height: 22)
                                Text(verbatim: note).font(.app(15)).lineSpacing(2).foregroundStyle(Color.appText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, 8)
    }
}

/// A newer build exists. Closing it, any way, holds the next one back for 12 hours.
struct AppUpdateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let release: AppRelease

    var body: some View {
        SmartSheet(tone: .neutral, icon: "arrow.down.circle.fill", title: L("Ada versi baru"),
                   message: L("Versi %@ (%lld) sudah tersedia.", release.version, release.build),
                   extra: { ReleaseNotes(release: release) },
                   footer: {
            SmartSheetFooter(primary: L("Perbarui"), secondary: L("Nanti saja"),
                             onPrimary: { openURL(AppUpdateStore.updateURL); dismiss() }, onSecondary: { dismiss() })
        })
    }
}

/// This build is below the required one: one button, no way out.
struct AppUpdateRequiredSheet: View {
    @Environment(\.openURL) private var openURL
    let release: AppRelease

    var body: some View {
        SmartSheet(tone: .neutral, icon: "arrow.down.circle.fill", title: L("Perbarui Sakuu untuk lanjut"),
                   message: L("Versi yang kamu pakai sudah tidak bisa dipakai lagi. Perbarui ke versi terbaru untuk melanjutkan."),
                   extra: { ReleaseNotes(release: release) },
                   footer: {
            SmartSheetFooter(primary: L("Perbarui"), onPrimary: { openURL(AppUpdateStore.updateURL) })
        })
        .interactiveDismissDisabled()
    }
}

/// Shown once, the first time a newer build opens.
struct WhatsNewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let release: AppRelease

    var body: some View {
        SmartSheet(tone: .neutral, icon: "sparkles", title: L("Yang baru di Sakuu"),
                   message: L("Versi %@ (%lld)", release.version, release.build),
                   extra: { ReleaseNotes(release: release) },
                   footer: { SmartSheetFooter(primary: L("Mengerti"), onPrimary: { dismiss() }) })
    }
}

/// On Beranda: asks for an update, or blocks, and tells what is new after one.
struct AppUpdateHost: ViewModifier {
    @ObservedObject private var store = AppUpdateStore.shared
    @Environment(\.scenePhase) private var scenePhase

    private func run() async {
        await store.check()
        await store.checkWhatsNew()
    }

    func body(content: Content) -> some View {
        content
            .task {
                // let Beranda settle first
                try? await Task.sleep(for: .seconds(1.5))
                await run()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await run() } }
            }
            .sheet(item: $store.available, onDismiss: { store.snooze() }) { release in
                AppUpdateSheet(release: release)
            }
            .sheet(item: $store.whatsNew) { release in
                WhatsNewSheet(release: release)
            }
            .sheet(isPresented: Binding(get: { store.blocking != nil }, set: { _ in })) {
                if let release = store.blocking { AppUpdateRequiredSheet(release: release) }
            }
    }
}

extension View {
    func appUpdateHost() -> some View { modifier(AppUpdateHost()) }
}

/// Profil › Riwayat versi: every build with its notes, newest first.
struct ReleaseHistoryView: View {
    @ObservedObject private var store = AppUpdateStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Riwayat versi").font(.app(34, weight: .bold)).tracking(-0.4).foregroundStyle(Color.appText)

                if !store.history.isEmpty {
                    VStack(alignment: .leading, spacing: 28) {
                        ForEach(store.history) { release in entry(release) }
                    }
                    .padding(.top, 24)
                } else if store.historyFailed {
                    ErrorStateView(message: L("Riwayat versi belum bisa dimuat.")) { Task { await store.loadHistory() } }.padding(.top, 40)
                } else if store.historyLoaded {
                    EmptyMessage(icon: "clock.arrow.circlepath", title: L("Belum ada riwayat"), message: L("Catatan tiap versi akan muncul di sini."))
                        .frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(Color.appBackground)
        .hidesSmartButton()
        .task { await store.loadHistory() }
    }

    private func entry(_ release: AppRelease) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L("Versi %@ (%lld)", release.version, release.build)).font(.app(17, weight: .semibold)).foregroundStyle(Color.appText)
                if release.build == AppUpdateStore.currentBuild {
                    Text("Versi yang kamu pakai").font(.app(13, weight: .medium)).foregroundStyle(Color.appPrimaryText)
                }
            }
            if let date = release.date {
                Text(date, format: .dateTime.day().month(.wide).year()).font(.app(13)).foregroundStyle(Color.appTextSecondary).padding(.top, 2)
            }
            ReleaseNotes(release: release)
        }
    }
}
