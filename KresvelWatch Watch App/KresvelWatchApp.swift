import SwiftUI

@main
struct KresvelWatch_Watch_AppApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .task { WatchConnection.shared.start() }
        }
    }
}
