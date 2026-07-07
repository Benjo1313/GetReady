import Foundation
import UIKit

enum GroupPlanPushBridge {
    static let deviceTokenDidUpdate = Notification.Name("GroupPlanPushBridge.deviceTokenDidUpdate")
    static let remoteNotificationDidArrive = Notification.Name("GroupPlanPushBridge.remoteNotificationDidArrive")

    static func requestRemoteNotificationsRegistration() {
        UIApplication.shared.registerForRemoteNotifications()
    }
}

final class GroupPlanApplicationDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        NotificationCenter.default.post(
            name: GroupPlanPushBridge.deviceTokenDidUpdate,
            object: nil,
            userInfo: ["deviceToken": deviceToken]
        )
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        NotificationCenter.default.post(
            name: GroupPlanPushBridge.remoteNotificationDidArrive,
            object: nil,
            userInfo: userInfo
        )
        completionHandler(.newData)
    }
}
