import SwiftUI

@main
@MainActor
struct ExamTimerApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        store.refresh()
                        store.syncTick()
                    } else if phase == .background {
                        store.saveDraft()
                        store.stopTick()
                    }
                }
        }
    }
}
