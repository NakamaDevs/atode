// Tests of the iOS host of the Pigeon calls (#19, #21). They run in the
// Runner app on the simulator: `mise run mobile:test:ios`.
import Foundation
import Testing

@testable import Runner

struct AtodeHostTests {
  let host = AtodeHost()

  @Test("GH19 decision 7: the app data is in Application Support")
  func dataFolderIsApplicationSupport() throws {
    let folder = try host.dataFolder()
    let expected = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
    #expect(folder == expected.path)
    #expect(FileManager.default.fileExists(atPath: folder))
  }

  @Test("GH19-AC7: the inbox is the inbox folder of the App Group")
  func inboxIsInTheAppGroup() throws {
    let group = try #require(
      FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: "group.com.nakamadevs.atode"),
      "the simulator build has no App Group container")
    let inbox = try #require(try host.inboxFolder())
    #expect(inbox == group.appendingPathComponent("inbox", isDirectory: true).path)
  }

  @Test("GH19 decision 7: the Share Extension cannot read the app data")
  func dataFolderIsOutsideTheAppGroup() throws {
    let group = try #require(
      FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: AtodeHost.appGroup))
    let data = URL(fileURLWithPath: try host.dataFolder()).resolvingSymlinksInPath().path
    let shared = group.resolvingSymlinksInPath().path
    #expect(!data.hasPrefix(shared))
    #expect(!shared.hasPrefix(data))
  }

  @Test("GH19 decision 6: iOS has no pending share")
  func takePendingShareIsNil() throws {
    #expect(try host.takePendingShare() == nil)
  }
}

/// The browser URLs of the swipe to the right on a saved link (GH-85).
@MainActor
struct ExternalLinksTests {
  @Test("GH-85: Safari takes x-safari-https; an http link gets no Safari URL")
  func safariUrl() {
    #expect(
      ExternalLinks.browserUrl(browserId: "safari", url: "https://example.com/a?b=1#c")?
        .absoluteString == "x-safari-https://example.com/a?b=1#c")
    // iOS has no x-safari-http. A plain http URL could go to another
    // default browser, and Atode does not change http to https.
    #expect(ExternalLinks.browserUrl(browserId: "safari", url: "http://example.com/") == nil)
  }

  @Test("GH-85: Chrome takes googlechromes for https and googlechrome for http")
  func chromeUrl() {
    #expect(
      ExternalLinks.browserUrl(browserId: "chrome", url: "https://example.com/a")?.absoluteString
        == "googlechromes://example.com/a")
    #expect(
      ExternalLinks.browserUrl(browserId: "chrome", url: "http://example.com/a")?.absoluteString
        == "googlechrome://example.com/a")
  }

  @Test("GH-85: Brave takes the whole URL, encoded, in open-url")
  func braveUrl() {
    #expect(
      ExternalLinks.browserUrl(browserId: "brave", url: "https://example.com/a?b=1&c=2#d")?
        .absoluteString
        == "brave://open-url?url=https%3A%2F%2Fexample.com%2Fa%3Fb%3D1%26c%3D2%23d")
  }

  @Test("GH-85: no URL for an unknown browser or a link that is not a web link")
  func refusals() {
    #expect(ExternalLinks.browserUrl(browserId: "dia", url: "https://example.com") == nil)
    #expect(ExternalLinks.browserUrl(browserId: "safari", url: "javascript:alert(1)") == nil)
    #expect(ExternalLinks.browserUrl(browserId: "chrome", url: "file:///etc/hosts") == nil)
  }

  @Test("GH-85: the simulator has Safari and no Chrome or Brave")
  func browsersOnTheSimulator() throws {
    let browsers = try ExternalLinks().browsers()
    #expect(browsers.map(\.id) == ["safari"])
    #expect(browsers.map(\.opensHttp) == [false])
  }
}
