import Foundation
@testable import MenderUpdateSwiftDriver
#if canImport(System)
import System
#elseif canImport(SystemPackage)
import SystemPackage
#endif
import Testing

private actor ProgressRecorder {
  var values = [Int]()

  func record(_ value: Int) {
    values.append(value)
  }
}

/// Writes a stand-in for `mender-update` that reports `progress` on standard error.
private func makeFakeMenderUpdate(progress: [Int]) throws -> URL {
  let url = FileManager.default.temporaryDirectory
    .appendingPathComponent("fake-mender-update-\(UUID().uuidString)")
  let lines = progress.map { "echo '\($0)%' >&2" }.joined(separator: "\n")
  try "#!/bin/sh\n\(lines)\nexit 0\n".write(to: url, atomically: true, encoding: .utf8)
  try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
  return url
}

@Test
func installAwaitsProgressCallbackInOrder() async throws {
  let progress = [0, 10, 50, 99, 100]
  let binary = try makeFakeMenderUpdate(progress: progress)
  defer { try? FileManager.default.removeItem(at: binary) }

  let driver = MenderUpdateSwiftDriver(binaryPath: FilePath(binary.path))
  let recorder = ProgressRecorder()

  try await driver.install(url: URL(fileURLWithPath: "/dev/null")) { value in
    // a slow consumer must not let later values overtake earlier ones
    if value < 50 { try? await Task.sleep(for: .milliseconds(20)) }
    await recorder.record(value)
  }

  #expect(await recorder.values == progress)
}
