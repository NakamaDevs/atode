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
    WebAuthHostSetup.setUp(binaryMessenger: registrar.messenger(), api: WebAuthBrowser())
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

  /// A browser that Atode can name. `probe` is a URL that only that
  /// browser opens. Each scheme of a probe is in
  /// `LSApplicationQueriesSchemes` of Info.plist: without it,
  /// `canOpenURL` says false.
  private struct Known {
    let id: String
    let name: String
    let probe: String
    let opensHttp: Bool
  }

  private static let known = [
    // x-safari-https is not documented by Apple. It opens Safari even when
    // another browser is the default. A Safari that the person deleted
    // does not answer it.
    // There is no x-safari-http (error 115 on iOS 27.2), so Safari takes
    // only https links from Atode.
    Known(
      id: "safari", name: "Safari", probe: "x-safari-https://example.com", opensHttp: false),
    // Documented in the Chromium source, docs/ios/opening_links.md.
    Known(id: "chrome", name: "Chrome", probe: "googlechromes://example.com", opensHttp: true),
    // The open-url route of Brave for iOS.
    Known(
      id: "brave", name: "Brave", probe: "brave://open-url?url=https%3A%2F%2Fexample.com",
      opensHttp: true),
  ]

  func browsers() throws -> [WebBrowser] {
    Self.known.compactMap { browser in
      guard let probe = URL(string: browser.probe), UIApplication.shared.canOpenURL(probe)
      else { return nil }
      return WebBrowser(id: browser.id, name: browser.name, opensHttp: browser.opensHttp)
    }
  }

  func openIn(browserId: String, url: String) async throws -> Bool {
    guard let target = Self.browserUrl(browserId: browserId, url: url) else { return false }
    return await UIApplication.shared.open(target, options: [:])
  }

  /// The URL that opens [url] in the browser with [browserId], or nil
  /// when the id or the URL is not known.
  static func browserUrl(browserId: String, url: String) -> URL? {
    guard let target = URL(string: url), let scheme = target.scheme?.lowercased(),
      scheme == "http" || scheme == "https"
    else {
      return nil
    }
    let rest = url.dropFirst(scheme.count)  // "://host/path"
    switch browserId {
    case "safari":
      // iOS has x-safari-https but no x-safari-http (error 115 on iOS
      // 27.2). An http link gets no URL: a plain http URL goes to the
      // default browser, which is not always Safari, and Atode never
      // changes http to https.
      return scheme == "https" ? URL(string: "x-safari-https\(rest)") : nil
    case "chrome":
      return URL(string: (scheme == "https" ? "googlechromes" : "googlechrome") + rest)
    case "brave":
      var allowed = CharacterSet.alphanumerics
      allowed.insert(charactersIn: "-._~")
      guard let encoded = url.addingPercentEncoding(withAllowedCharacters: allowed) else {
        return nil
      }
      return URL(string: "brave://open-url?url=\(encoded)")
    default:
      return nil
    }
  }

  /// Shows the share sheet over the top screen. On iPad the sheet is a
  /// popover, so it needs a place: the middle of the window.
  func share(url: String) throws -> Bool {
    guard let target = URL(string: url) else { return false }
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
    guard let window = windows.first(where: \.isKeyWindow) ?? windows.first,
      var top = window.rootViewController
    else {
      return false
    }
    while let shown = top.presentedViewController { top = shown }
    let sheet = UIActivityViewController(activityItems: [target], applicationActivities: nil)
    if let popover = sheet.popoverPresentationController {
      popover.sourceView = top.view
      popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
      popover.permittedArrowDirections = []
    }
    top.present(sheet, animated: true)
    return true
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

/// The browser of the GitHub hand-off (GH22-AC14):
/// `ASWebAuthenticationSession` with an `https` callback on our host. iOS
/// gives the matching redirect to the session, so the code never reaches a
/// page. The session shares the cookies of Safari.
final class WebAuthBrowser: NSObject, WebAuthHost,
  ASWebAuthenticationPresentationContextProviding
{
  private var session: ASWebAuthenticationSession?

  func httpsCallbackAvailable() throws -> Bool {
    if #available(iOS 17.4, *) { return true }
    return false
  }

  func open(url: String, callbackHost: String, callbackPath: String) async throws -> String {
    guard #available(iOS 17.4, *) else {
      throw PigeonError(code: "unsupported", message: nil, details: nil)
    }
    guard let start = URL(string: url) else {
      throw PigeonError(code: "failed", message: nil, details: nil)
    }
    return try await withCheckedThrowingContinuation { continuation in
      DispatchQueue.main.async {
        // One browser at a time.
        guard self.session == nil else {
          continuation.resume(throwing: PigeonError(code: "failed", message: nil, details: nil))
          return
        }
        let session = ASWebAuthenticationSession(
          url: start, callback: .https(host: callbackHost, path: callbackPath)
        ) { returned, error in
          self.session = nil
          if let returned {
            continuation.resume(returning: returned.absoluteString)
            return
          }
          // The error text stays on the phone: Dart gets the code only.
          let canceled =
            (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
          continuation.resume(
            throwing: PigeonError(
              code: canceled ? "canceled" : "failed", message: nil, details: nil))
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        self.session = session
        if !session.start() {
          self.session = nil
          continuation.resume(throwing: PigeonError(code: "failed", message: nil, details: nil))
        }
      }
    }
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
    return windows.first(where: \.isKeyWindow) ?? windows.first ?? ASPresentationAnchor()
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
