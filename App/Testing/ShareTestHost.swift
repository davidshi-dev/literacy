#if DEBUG
import LiteracyKit
import SwiftUI
import UIKit

/// A screen that opens the system share sheet on something the UI tests chose, so the real share extension runs in
/// its own process on the simulator, as it does from Photos or Files (`UITests/ViewingFlowsUITests`). Opened by
/// launching the app with `-uitest-share-host`; not part of a release build.
///
/// - `-uitest-share-kind image | pdf | text`: what is shared; `-uitest-share-path <path or text>`: the file to share,
///   or the text itself (`|` is a line break).
/// - `host-store-file` says whether the group's store file exists (`-uitest-store hidden` keeps it away, so a share
///   comes before the app has ever opened its list); `host-scan` fills `host-stored-images` with the largest image
///   stored in the app's and the group's containers (`StoredImageScan`).
/// - The app's stand-ins (`-uitest-translator`, `-uitest-voice`) are copied to the app group's defaults, because
///   the extension has no launch arguments of its own (`UITestProfile.defaults`).
struct ShareTestHost: View {
    static let launchArgument = "-uitest-share-host"
    @State private var sharing = false
    @State private var scan = "not scanned"

    private var storeFile: String {
        FileManager.default.fileExists(atPath: VocabularyStore.groupStoreURL(appGroupID: AppGroup.id).path)
            ? "store file: present" : "store file: absent"
    }

    private var items: [Any] {
        let defaults = UserDefaults.standard
        let path = defaults.string(forKey: "uitest-share-path") ?? ""
        switch defaults.string(forKey: "uitest-share-kind") {
        case "text": return [path.replacingOccurrences(of: "|", with: "\n")]   // a launch argument holds no line break
        // Files, as Photos and Files hand them over (a UIImage would be archived by UIKit, which no app sends).
        default: return [URL(fileURLWithPath: path)]
        }
    }

    var body: some View {
        VStack(spacing: 24) {
            Text("Share test host").font(.title2)
            Button("Share") { sharing = true }.accessibilityIdentifier("host-share")
            // What a flow reads after a share: whether the group's store file exists, and the largest stored image.
            Text(storeFile).accessibilityIdentifier("host-store-file")
            Button("Scan stored images") {
                Task {
                    let found = await Task.detached { StoredImageScan.largest() }.value
                    scan = "largest=\(found.side) in \(found.where) limit=\(StoredImageScan.cropLimit)"
                }
            }
            .accessibilityIdentifier("host-scan")
            Text(scan).accessibilityIdentifier("host-stored-images")
        }
        .sheet(isPresented: $sharing) { ActivitySheet(items: items).presentationDetents([.large]) }
        .task { sharing = true }
    }

    /// Mirrors the stand-in choices to where the extension can read them.
    static func shareStandIns() {
        let (standard, group) = (UserDefaults.standard, AppGroup.defaults)
        for key in ["uitest-translator", "uitest-voice"] {
            if let value = standard.string(forKey: key) { group.set(value, forKey: key) } else { group.removeObject(forKey: key) }
        }
    }
}

private struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
