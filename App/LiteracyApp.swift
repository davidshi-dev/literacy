import AppIntents
import SwiftData
import SwiftUI
import LiteracyKit
import UIKit
import UserNotifications
import os

/// Wakes the app for a finished background upload (007-telemetry-logging).
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// A tap on the daily talk reminder opens Talk (013).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = response.notification.request.identifier
        await MainActor.run {
            if id.hasPrefix(SystemNudgeScheduler.prefix) { AppServices.shared.talkRequested = true }
            else if id.hasPrefix(UserNotificationAlarmNotifier.warnPrefix) || id.hasPrefix(UserNotificationAlarmNotifier.backupPrefix) {
                AppServices.shared.alarmsRequested = true
            }
        }
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        nonisolated(unsafe) let done = completionHandler
        guard identifier == BackgroundTransport.sessionIdentifier,
              let transport = AppServices.shared.delivery.transport as? BackgroundTransport else { return done() }
        transport.handleEvents { DispatchQueue.main.async { done() } }
    }
}

@main
struct LiteracyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var services = AppServices.shared
    @State private var router = CaptureRouter.shared

    init() {
        #if DEBUG
        UITestProfile.applyLaunchArguments()
        UITestProfile.resetGate(defaults: AppGroup.defaults)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains(KeyboardTestHost.launchArgument) {
                KeyboardTestHost()
            } else if ProcessInfo.processInfo.arguments.contains(ShareTestHost.launchArgument) {
                ShareTestHost()
            } else if UITestProfile.wordWidgetGallery {
                WordWidgetGallery()
            } else {
                root
            }
            #else
            root
            #endif
        }
    }
}

extension LiteracyApp {
    private var root: some View {
        RootView(services: services, router: router)
            .modelContainer(services.store.container)
            #if DEBUG
            .onAppear(perform: loadDebugCapture)
            .overlay(alignment: .topLeading) {
                if StallLog.logsStalls { StallMeterView(container: services.store.container) }
            }
            .overlay(alignment: .bottomLeading) { DebugTriggers().padding(.leading, 2).padding(.bottom, 400) }
            #endif
    }
}

#if DEBUG
extension LiteracyApp {
    /// Simulator testing without the Shortcut: launch with LITERACY_DEBUG_CAPTURE=/path/to.png.
    func loadDebugCapture() {
        if UITestProfile.opensTheCameraThroughTheIntent {
            // With the probes on it waits, so a flow is ready to watch the countdown.
            let wait = StallLog.logsStalls
            Task { @MainActor in
                if wait { try? await Task.sleep(for: .seconds(4)) }
                _ = try? await OpenCameraIntent().perform()
            }
        }
        guard let paths = ProcessInfo.processInfo.environment["LITERACY_DEBUG_CAPTURE"] else { return }
        // Several paths joined with ":" open one after another, each when the one before is closed, so a flow can
        // time a second capture without relaunching.
        let files = paths.split(separator: ":").map { path in
            path.hasPrefix("/") ? String(path) : URL.documentsDirectory.appending(path: String(path)).path   // on device
        }
        let probes = StallLog.logsStalls
        Task { @MainActor in
            // With the probes on, the first capture waits so a flow can get ready before it runs.
            if probes { try? await Task.sleep(for: .seconds(4)) }
            StallMeter.shared.reset()
            for (index, path) in files.enumerated() {
                guard let data = FileManager.default.contents(atPath: path) else { continue }
                if index > 0 {   // wait for the one before to show (it decodes first), then for its Close; 10 minutes at most
                    var polls = 0
                    var shown = false
                    while polls < 6_000 {
                        if !router.isIdle { shown = true } else if shown { break }
                        try? await Task.sleep(for: .milliseconds(100))
                        polls += 1
                    }
                    guard polls < 6_000 else { return }
                }
                if UITestProfile.capturesThroughTheIntent {
                    let intent = TranslateScreenshotIntent()
                    intent.screenshot = IntentFile(data: data, filename: "screenshot.png", type: .png)
                    _ = try? await intent.perform()
                } else {
                    router.present(imageData: data)
                }
            }
        }
    }
}
#endif

/// The word a widget's link opened: its stored entry (resolved by id, as the list does) and its level.
private struct OpenedWord: Identifiable {
    let entry: VocabEntry
    let level: Int?
    var id: PersistentIdentifier { entry.persistentModelID }
}

struct RootView: View {
    let services: AppServices
    let router: CaptureRouter
    @AppStorage("setupComplete") private var setupComplete = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var camera = CameraModel.standard
    @State private var tab = AppTab.toLearn
    @State private var barHeight: CGFloat = 0
    @Bindable private var alarms = AlarmServices.shared
    @State private var openedWord: OpenedWord?

    var body: some View {
        content
            // Attached here, not to the list: a capture arriving (e.g. the Shortcut cold-
            // launching the app) must be able to replace the list while setup is up.
            .sheet(isPresented: Binding(get: { !setupComplete && router.isIdle }, set: { _ in })) {
                SetupView(services: services,
                          onWordHoursChange: services.wordPlanChanged, onDone: { setupComplete = true })
                    .interactiveDismissDisabled()
            }
            // Telemetry cleanup runs while the app is open, never during a
            // capture, so no capture pays for it: on opening, every 10 minutes, and after closing
            // a capture.
            .task { await camera.prepare() }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await services.collectWordsDue()
                Task { await services.refreshNudge() }
                Task { await services.refreshGate() }
                let delivery = services.delivery
                Task.detached(priority: .utility) { await delivery.flush() }
                while !Task.isCancelled {
                    if router.isIdle { maintainTelemetry() }
                    try? await Task.sleep(for: .seconds(600))
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { Task { await services.refreshNudge() } }   // after practice, so an emptied day does not fire
                switch phase {
                case .background: router.sceneWentToBackground()
                case .active:
                    router.sceneBecameActive()
                    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
                    #if DEBUG
                    let skipsStatusBar = UITestProfile.skipsSceneStatusBar
                    #else
                    let skipsStatusBar = false
                    #endif
                    if !skipsStatusBar, let bar = scene?.statusBarManager?.statusBarFrame.height, bar > 0, let screen = scene?.screen.bounds.height, screen > 0 {
                        services.statusBarFraction = bar / screen
                    }
                    Task { await alarms.show() }
                default: break
                }
            }
            .onChange(of: router.isIdle) { _, idle in
                if idle { maintainTelemetry() }
            }
            .task { await alarms.start() }
            .onChange(of: services.alarmsRequested, initial: true) { _, requested in
                if requested { tab = .alarms; services.alarmsRequested = false }
            }
            #if DEBUG
            .task { if UITestProfile.nudgeTappedAtLaunch { services.talkRequested = true } }
            #endif
            .onOpenURL(perform: openWord)
            #if DEBUG
            .task {
                if let url = UITestProfile.wordLinkToOpen(language: services.languages.language.id,
                                                          native: services.languages.native.minimalIdentifier) { openWord(url) }
            }
            #endif
            .sheet(item: $openedWord) { opened in
                NavigationStack {
                    EntryDetailView(entry: opened.entry, services: services, onChange: {}, level: opened.level)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { openedWord = nil } } }
                }
            }
            .fullScreenCover(isPresented: Binding(get: { services.talkRequested }, set: { services.talkRequested = $0 })) {
                NavigationStack { services.talkView(word: nil) { services.talkRequested = false } }
            }
            .fullScreenCover(isPresented: $alarms.isAnswering) {
                AlarmChallengeView(alarms: alarms, services: services, onClose: alarms.close)
            }
    }

    /// A word widget's link (017-daily-word): what is due is collected first, then the word's entry opens. A link that
    /// is not ours, or a word the list does not hold, shows nothing.
    private func openWord(_ url: URL) {
        guard let link = WordLink(url: url) else { return }
        Task {
            await services.collectWordsDue()
            guard let item = await services.listItem(for: link),
                  let entry = try? services.store.entries(withIDs: [item.id]).first else { return }
            openedWord = OpenedWord(entry: entry, level: item.level)
        }
    }

    /// The app's telemetry folder and the one the share extension writes to.
    private func maintainTelemetry() {
        TelemetryWriter.app.maintain()
        TelemetryWriter.group.maintain()
    }

    @ViewBuilder private var content: some View {
        if let error = services.storeError {
            StoreRecoveryView(error: error, retry: services.retryStore)
        } else {
            capture
        }
    }

    @ViewBuilder private var capture: some View {
        switch router.state {
        case .showing(let capture):
            TranslatedScreenView(session: capture.session, receivedAt: capture.receivedAt, mode: capture.mode,
                                 services: services, showsClose: !capture.fromCard,
                                 talkView: services.talkView,
                                 onClose: { router.close(capture) }, onShowNew: { router.close(showing: $0) })
                .id(capture.id)
        case .unreadable:
            ContentUnavailableView {
                Label("Couldn't read that screenshot", systemImage: "photo.badge.exclamationmark")
            } actions: {
                Button("Close") { router.close() }
            }
        case .camera:
            CameraView(model: camera, onClose: { router.close() })
                .task {
                    guard router.autoShutter else { return }
                    guard let data = await camera.captureAfterCountdown() else { return }
                    router.present(imageData: data, origin: .viewing, mode: "camera", fillingAspect: camera.previewAspect)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { bar(cameraOpen: true) }
        case .none:
            tabContent
                .overlay(alignment: .bottom) {
                    bar(cameraOpen: false).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
                }
        }
    }

    /// The system's tab container keeps each visited tab alive, so a practice session or a half-typed alarm is still
    /// there on return; its own bar is hidden because the app's bar (with the photo button) replaces it.
    /// The hidden-bar TabView doesn't pass an outer inset to its tabs, so each tab insets its own content by the bar's
    /// measured height (`aboveTheBar`, the raised photo button included): lists end above the bar.
    private var tabContent: some View {
        TabView(selection: $tab) {
            ForEach(AppTab.allCases, id: \.self) { screen in
                tabScreen(screen)
                    .toolbarVisibility(.hidden, for: .tabBar)
                    .tabItem { Text("") }
                    .tag(screen)
            }
        }
        .barHeight(barHeight)
    }

    @ViewBuilder private func tabScreen(_ screen: AppTab) -> some View {
        switch screen {
        case .toLearn: ToLearnListView(services: services, captureWords: router.listWords)
        case .practice: PracticeView(services: services, isActive: tab == .practice, onClose: { tab = .toLearn })
        case .alarms: AlarmListView(alarms: alarms)
        case .gate: NavigationStack { GateSetupView(services: services).aboveTheBar() }
        }
    }

    /// One tap opens the camera, the next takes the photo and opens its translated view.
    private func bar(cameraOpen: Bool) -> some View {
        BottomBar(services: services, selected: $tab, cameraOpen: cameraOpen) {
            guard cameraOpen else { tab = .toLearn; return router.openCamera() }
            camera.cancelCountdown()
            Task {
                guard let data = await camera.capture() else { return }
                router.present(imageData: data, origin: .viewing, mode: "camera", fillingAspect: camera.previewAspect)
            }
        }
    }
}

/// Shown when the To Learn list can't be opened at launch. Nothing here deletes, resets or
/// recreates the list; Retry opens it again and the report carries only the error text.
struct StoreRecoveryView: View {
    let error: String
    let retry: () -> Void
    @State private var draft: ReportDraft?

    var body: some View {
        ContentUnavailableView {
            Label("Can't open your To Learn list", systemImage: "exclamationmark.triangle")
        } description: {
            Text("Your words are still on this iPhone and nothing has been changed. Try again, or send a report.")
        } actions: {
            Button("Retry", action: retry).buttonStyle(.borderedProminent)
            Button("Send a report") {
                draft = ReportDraft(screen: "Launch: To Learn list", translatedView: nil, content: nil,
                                    description: "The To Learn list couldn't be opened: \(error)")
            }
        }
        .sheet(item: $draft) { ReportView(draft: $0) }
    }
}
