import SwiftUI
#if targetEnvironment(macCatalyst)
import UIKit
#endif

extension View {
    /// On Mac, keeps the window at a size the layout was designed for. Does nothing on iPhone and iPad.
    func macWindowSize() -> some View {
        #if targetEnvironment(macCatalyst)
        return self.onAppear { MacWindow.apply() }
        #else
        return self
        #endif
    }
}

#if targetEnvironment(macCatalyst)
@MainActor
enum MacWindow {
    static func apply() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene, let limits = windowScene.sizeRestrictions else { continue }
            if ProcessInfo.processInfo.arguments.contains("-mac-screenshot") {
                // Fixed size so App Store screenshots come out the same every time.
                let size = CGSize(width: 1180, height: 760)
                limits.minimumSize = size
                limits.maximumSize = size
            } else {
                limits.minimumSize = CGSize(width: 720, height: 640)
                limits.maximumSize = CGSize(width: 2400, height: 1600)
            }
        }
    }
}
#endif
