import SwiftUI

@main
struct FreyjaApp: App {
    var body: some Scene {
        WindowGroup {
            CameraScreen(backgroundKind: BackgroundSourceKind.launchPreference)
        }
    }
}
