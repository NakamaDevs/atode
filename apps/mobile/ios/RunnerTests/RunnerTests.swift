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
