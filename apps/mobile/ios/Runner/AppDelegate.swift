import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AtodeHost") else {
      return
    }
    let host = AtodeHost()
    AppHostSetup.setUp(binaryMessenger: registrar.messenger(), api: host)
    ShareHostSetup.setUp(binaryMessenger: registrar.messenger(), api: host)
  }
}

/// The platform side of the Pigeon calls on iOS (#19).
final class AtodeHost: AppHost, ShareHost {
  static let appGroup = "group.com.nakamadevs.atode"

  /// The app's private folder: Application Support, outside the App Group,
  /// so the Share Extension cannot read the store.
  func dataFolder() throws -> String {
    let folder = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    return folder.path
  }

  /// The inbox in the App Group container, or nil when the container is not
  /// available (V2-AC13).
  func inboxFolder() throws -> String? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: AtodeHost.appGroup)?
      .appendingPathComponent("inbox", isDirectory: true).path
  }

  /// iOS has no share intent: the Share Extension writes to the inbox.
  func takePendingShare() throws -> SharedItem? { nil }
}
