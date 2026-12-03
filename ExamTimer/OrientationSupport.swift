import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationMask: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Self.orientationMask
    }
}

enum OrientationSupport {
    static var isLandscape: Bool {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else { return false }
        return scene.interfaceOrientation.isLandscape
    }

    static func set(_ mask: UIInterfaceOrientationMask,
                    request: UIInterfaceOrientationMask? = nil,
                    completion: ((Bool) -> Void)? = nil) {
        AppDelegate.orientationMask = mask

        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            completion?(false)
            return
        }

        let root = scene.keyWindow?.rootViewController
        root?.setNeedsUpdateOfSupportedInterfaceOrientations()

        guard let request else {
            completion?(true)
            return
        }

        scene.requestGeometryUpdate(.iOS(interfaceOrientations: request)) { error in
            DispatchQueue.main.async {
                completion?(error == nil)
            }
        }
    }
}
