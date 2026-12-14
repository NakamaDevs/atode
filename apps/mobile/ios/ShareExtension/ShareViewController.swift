// The Atode Share Extension (#19, V2-AC12, V2-AC14). It runs no Flutter.
// It writes the shared URL or text as one JSON file to the App Group inbox,
// shows "Saved to Atode", and closes. The app saves the file when it starts
// or resumes. The extension never reads the token.
import UIKit
import UniformTypeIdentifiers

let appGroup = "group.com.nakamadevs.atode"

final class ShareViewController: UIViewController {
  private let label = UILabel()
  private var started = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    label.text = "Saving…"
    label.font = .preferredFont(forTextStyle: .headline)
    label.accessibilityIdentifier = "atode-share-status"
    label.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(label)
    NSLayoutConstraint.activate([
      label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
    ])
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !started else { return }
    started = true
    Task { await share() }
  }

  /// Reads the first URL and the first text of the shared items.
  @MainActor private func share() async {
    var url: String?
    var text: String?
    var subject: String?
    for item in extensionContext?.inputItems as? [NSExtensionItem] ?? [] {
      subject = subject ?? (item.attributedTitle ?? item.attributedContentText)?.string
      for provider in item.attachments ?? [] {
        let item = url == nil ? await load(provider, UTType.url) : nil
        // Some apps give the URL as its data representation.
        let link = (item as? URL) ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
        if let link, !link.isFileURL {
          url = link.absoluteString
        } else if text == nil, let value = await load(provider, UTType.plainText) as? String {
          text = value
        }
      }
    }
    guard url != nil || text != nil else {
      return finish("Nothing to save", saved: false)
    }
    let at = ISO8601DateFormatter().string(from: Date())
    func record(_ text: String?) -> Data? {
      let fields: [String: Any] = [
        "v": 1, "url": url ?? NSNull(), "text": text ?? NSNull(),
        "subject": subject ?? NSNull(), "at": at,
      ]
      return try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
    }
    // The app rejects a file over 64 KiB. A long text with a URL keeps the URL.
    let limit = 64 * 1024
    var data = record(text)
    if (data?.count ?? 0) > limit, url != nil { data = record(nil) }
    guard let data, data.count <= limit else {
      return finish("Too long to save", saved: false)
    }
    do {
      try write(data)
      finish("Saved to Atode", saved: true)
    } catch {
      finish("Atode could not save this", saved: false)
    }
  }

  private func load(_ provider: NSItemProvider, _ type: UTType) async -> Any? {
    guard provider.hasItemConformingToTypeIdentifier(type.identifier) else { return nil }
    return try? await provider.loadItem(forTypeIdentifier: type.identifier)
  }

  /// Writes the record to inbox/.tmp first, then renames it into inbox/, so
  /// the app never reads a half-written file.
  private func write(_ data: Data) throws {
    let files = FileManager.default
    guard let group = files.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else {
      throw CocoaError(.fileNoSuchFile)
    }
    let inbox = group.appendingPathComponent("inbox", isDirectory: true)
    let temporary = inbox.appendingPathComponent(".tmp", isDirectory: true)
    try files.createDirectory(at: temporary, withIntermediateDirectories: true)
    let name = "\(UUID().uuidString).json"
    try data.write(to: temporary.appendingPathComponent(name))
    try files.moveItem(
      at: temporary.appendingPathComponent(name), to: inbox.appendingPathComponent(name))
  }

  private func finish(_ message: String, saved: Bool) {
    label.text = message
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
      if saved {
        self?.extensionContext?.completeRequest(returningItems: nil)
      } else {
        self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
      }
    }
  }
}
