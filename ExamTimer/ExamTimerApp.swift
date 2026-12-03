import SwiftUI
import UserNotifications

@main
@MainActor
struct ExamTimerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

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
                    }
                }
        }
    }
}
