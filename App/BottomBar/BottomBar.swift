import SwiftUI

/// The main screen's bottom bar (002-viewing-capture FR-012). The photo button sits in the middle of its
/// own layer, so buttons added to either side by later features never move it.
struct BottomBar: View {
    let cameraOpen: Bool
    let onPhoto: () -> Void

    var body: some View {
        ZStack {
            PhotoButton(cameraOpen: cameraOpen, action: onPhoto)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(cameraOpen ? AnyShapeStyle(.black) : AnyShapeStyle(.bar))
    }
}
