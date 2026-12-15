import AuthenticationServices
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
    PasskeyHostSetup.setUp(binaryMessenger: registrar.messenger(), api: PasskeySheet())
    LinkHostSetup.setUp(binaryMessenger: registrar.messenger(), api: ExternalLinks())
  }
}

/// Opens a saved link outside the app (GH-85). `UIApplication.open` gives
/// an http or https URL to the default browser of the person, Safari
/// unless they chose another in Settings. The URL never opens in the app.
final class ExternalLinks: LinkHost {
  func openExternal(url: String) async throws -> Bool {
    guard let target = URL(string: url),
      let scheme = target.scheme?.lowercased(), scheme == "http" || scheme == "https"
    else {
      return false
    }
    return await UIApplication.shared.open(target, options: [:])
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

/// The passkey sheet of the system (GH22-AC12). The relying party comes
/// from the server, and the associated domain
/// `webcredentials:atode.nakamadevs.com` lets the app use it.
final class PasskeySheet: NSObject, PasskeyHost, ASAuthorizationControllerDelegate,
  ASAuthorizationControllerPresentationContextProviding
{
  private var continuation: CheckedContinuation<PasskeyAssertion, Error>?
  private var controller: ASAuthorizationController?

  func signIn(relyingPartyId: String, challenge: String) async throws -> PasskeyAssertion {
    guard #available(iOS 16.0, *) else {
      throw PigeonError(code: "unsupported", message: nil, details: nil)
    }
    guard let bytes = Data(base64URL: challenge) else {
      throw PigeonError(code: "failed", message: nil, details: nil)
    }
    return try await withCheckedThrowingContinuation { continuation in
      DispatchQueue.main.async {
        // One sheet at a time.
        guard self.continuation == nil else {
          continuation.resume(throwing: PigeonError(code: "failed", message: nil, details: nil))
          return
        }
        self.continuation = continuation
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(
          relyingPartyIdentifier: relyingPartyId)
        let request = provider.createCredentialAssertionRequest(challenge: bytes)
        request.userVerificationPreference = .required
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller
        controller.performRequests()
      }
    }
  }

  func authorizationController(
    controller: ASAuthorizationController,
    didCompleteWithAuthorization authorization: ASAuthorization
  ) {
    guard
      let credential = authorization.credential
        as? ASAuthorizationPlatformPublicKeyCredentialAssertion
    else {
      finish(.failure(PigeonError(code: "failed", message: nil, details: nil)))
      return
    }
    finish(
      .success(
        PasskeyAssertion(
          credentialId: credential.credentialID.base64URL,
          clientDataJson: credential.rawClientDataJSON.base64URL,
          authenticatorData: credential.rawAuthenticatorData.base64URL,
          signature: credential.signature.base64URL,
          userHandle: credential.userID.base64URL)))
  }

  func authorizationController(
    controller: ASAuthorizationController, didCompleteWithError error: Error
  ) {
    // The error text stays on the phone: Dart gets the code only.
    let canceled = (error as? ASAuthorizationError)?.code == .canceled
    finish(
      .failure(PigeonError(code: canceled ? "canceled" : "failed", message: nil, details: nil)))
  }

  func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
    return windows.first(where: \.isKeyWindow) ?? windows.first ?? ASPresentationAnchor()
  }

  private func finish(_ result: Result<PasskeyAssertion, Error>) {
    let waiting = continuation
    continuation = nil
    controller = nil
    waiting?.resume(with: result)
  }
}

extension Data {
  /// Reads base64url text with or without padding.
  init?(base64URL text: String) {
    var base64 = text.replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")
    base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
    self.init(base64Encoded: base64)
  }

  /// Base64url text without padding, as the server reads it.
  var base64URL: String {
    base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}
