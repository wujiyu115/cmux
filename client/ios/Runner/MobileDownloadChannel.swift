import Darwin
import Flutter
import UIKit

/// Native half of the paired file-download export on iOS.
///
/// Method `publish` takes `{path, filename}`:
///  - `path` must be a regular file inside the app's download staging directory
///    (`teampilot_download_staging` under Library/Caches, as returned by
///    `path_provider` on iOS). Both paths are
///    canonicalised with `realpath(3)`, so neither a `..` segment nor a symlink
///    planted inside staging can redirect the read outside of it. The same rule
///    is enforced on Android by `MobileDownloadChannel.kt`.
///  - `filename` is validated with the same rules as the Dart side
///    (`MobileDownloadStore.validateFilename`).
///
/// Unlike Android, iOS has no shared "Downloads" collection that an app may
/// write to silently: the user picks the Files location through
/// `UIDocumentPickerViewController(forExporting:asCopy:)`. The staged part is
/// therefore cloned (APFS `clonefile`, falling back to a copy) into
/// `<tmp>/teampilot_download_export/<uuid>/<filename>` first, because the
/// picker exports the source under its own file name. That temporary export is
/// removed as soon as the picker finishes, whether the user picked a location
/// or cancelled.
///
/// Threading and lifecycle:
///  - the validation and the clone run on a private serial queue, so a large
///    file never blocks the main thread;
///  - the picker is presented (and the `FlutterResult` completed) on the main
///    thread only;
///  - at most one export can be prepared or pending at a time, further calls
///    fail with `busy`;
///  - if the app is not active, or no screen can present the picker, the export
///    is discarded and the call fails with `unavailable` instead of leaving a
///    dangling result behind.
final class MobileDownloadChannel: NSObject {
  /// Kept in sync with `mobileDownloadChannelName` in
  /// `lib/services/pairing/mobile_download_store.dart`.
  static let channelName = "teampilot/mobile_downloads"

  /// Kept in sync with `mobileDownloadStagingDirName` in the Dart store.
  static let stagingDirectoryName = "teampilot_download_staging"

  /// Temporary directory holding the export-named clone handed to the picker.
  static let exportDirectoryName = "teampilot_download_export"

  static let maxFilenameLength = 120
  static let maxPathLength = 4096

  private let channel: FlutterMethodChannel
  private let workQueue = DispatchQueue(
    label: "com.hhoa.teampilot.download", qos: .userInitiated)
  /// True from the moment a `publish` call is accepted until the picker has
  /// finished (or the export failed). Only touched on the main thread.
  private var busy = false
  /// The export waiting for the document picker, if any. Main thread only.
  private var pending: PendingExport?

  private struct PendingExport {
    let result: FlutterResult
    let exportDirectory: URL
  }

  private struct PreparedExport {
    let fileURL: URL
    let exportDirectory: URL
  }

  private struct ExportFailure: Error {
    let code: String
    let message: String
  }

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: MobileDownloadChannel.channelName, binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  /// Detaches the channel handler and fails any export that is still waiting
  /// for the user. Called when the engine goes away.
  func dispose() {
    channel.setMethodCallHandler(nil)
    let current = pending
    pending = nil
    busy = false
    if let current = current {
      Self.removeExportDirectory(current.exportDirectory)
      current.result(
        FlutterError(code: "cancelled", message: "export cancelled", details: nil))
    }
  }

  // MARK: - Method channel

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [self] in handle(call, result: result) }
      return
    }
    guard call.method == "publish" else {
      result(FlutterMethodNotImplemented)
      return
    }
    let arguments = call.arguments as? [String: Any]
    let rawPath = arguments?["path"] as? String
    let rawFilename = arguments?["filename"] as? String
    guard let path = rawPath, let filename = rawFilename else {
      result(
        FlutterError(
          code: "invalid_args", message: "path and filename are required", details: nil))
      return
    }
    guard !busy else {
      result(
        FlutterError(
          code: "busy", message: "an export is already in progress", details: nil))
      return
    }
    guard let name = Self.validateFilename(filename) else {
      result(
        FlutterError(
          code: "invalid_args", message: "filename is not safe to export", details: nil))
      return
    }
    busy = true
    workQueue.async { [self] in
      do {
        let prepared = try prepareExport(sourcePath: path, filename: name)
        DispatchQueue.main.async {
          self.present(prepared: prepared, result: result)
        }
      } catch let failure as ExportFailure {
        DispatchQueue.main.async {
          self.busy = false
          result(
            FlutterError(code: failure.code, message: failure.message, details: nil))
        }
      } catch {
        DispatchQueue.main.async {
          self.busy = false
          result(
            FlutterError(
              code: "publish_failed",
              message: error.localizedDescription,
              details: nil))
        }
      }
    }
  }

  // MARK: - Validation and staging (background queue)

  /// Clones the staged part into a fresh export directory under its desired
  /// name. Runs off the main thread; nothing here holds a whole file in memory.
  private func prepareExport(sourcePath: String, filename: String) throws
    -> PreparedExport
  {
    let source = try Self.resolveStagedPart(sourcePath)
    let manager = FileManager.default
    let exportRoot = manager.temporaryDirectory.appendingPathComponent(
      Self.exportDirectoryName, isDirectory: true)
    try? manager.createDirectory(at: exportRoot, withIntermediateDirectories: true)
    // Only one export can be in flight, so anything left in the export root is
    // debris from a previous pick or a killed process.
    if let stale = try? manager.contentsOfDirectory(
      at: exportRoot, includingPropertiesForKeys: nil)
    {
      for item in stale {
        try? manager.removeItem(at: item)
      }
    }
    let exportDirectory = exportRoot.appendingPathComponent(
      UUID().uuidString, isDirectory: true)
    do {
      try manager.createDirectory(at: exportDirectory, withIntermediateDirectories: true)
    } catch {
      throw ExportFailure(
        code: "publish_failed", message: "could not create the export directory")
    }
    let destination = exportDirectory.appendingPathComponent(filename, isDirectory: false)
    // APFS clone: near-instant and free for a multi-gigabyte download. Same
    // volume is not guaranteed (tmp vs. an external cache location), so fall
    // back to a streaming copy.
    if clonefile(source.path, destination.path, 0) != 0 {
      do {
        try manager.copyItem(at: source, to: destination)
      } catch {
        try? manager.removeItem(at: exportDirectory)
        throw ExportFailure(
          code: "publish_failed", message: "could not stage the export file")
      }
    }
    return PreparedExport(fileURL: destination, exportDirectory: exportDirectory)
  }

  /// Canonicalises the incoming path and requires it to be a regular file
  /// inside the app's download staging directory.
  private static func resolveStagedPart(_ rawPath: String) throws -> URL {
    guard !rawPath.isEmpty, rawPath.count <= maxPathLength else {
      throw ExportFailure(code: "invalid_source", message: "staged path is out of range")
    }
    // path_provider_foundation uses NSCachesDirectory for getTemporaryDirectory().
    let caches = try FileManager.default.url(
      for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
    let staging = caches.appendingPathComponent(stagingDirectoryName, isDirectory: true)
    guard let stagingCanonical = canonicalPath(staging.path) else {
      throw ExportFailure(
        code: "invalid_source", message: "download staging is unavailable")
    }
    guard let sourceCanonical = canonicalPath(rawPath) else {
      throw ExportFailure(code: "invalid_source", message: "staged path is not usable")
    }
    // canonicalPath resolved every symlink, so a link planted inside staging
    // cannot redirect the read elsewhere.
    guard sourceCanonical.hasPrefix(stagingCanonical + "/") else {
      throw ExportFailure(
        code: "invalid_source",
        message: "staged part must live in the app download staging directory")
    }
    var isDirectory: ObjCBool = false
    guard
      FileManager.default.fileExists(atPath: sourceCanonical, isDirectory: &isDirectory),
      !isDirectory.boolValue
    else {
      throw ExportFailure(code: "invalid_source", message: "staged part is not a file")
    }
    return URL(fileURLWithPath: sourceCanonical, isDirectory: false)
  }

  /// `realpath` resolves `..` and symlinks and fails for a missing path, so a
  /// non-existent or escaping source never passes validation.
  private static func canonicalPath(_ path: String) -> String? {
    guard let resolved = realpath(path, nil) else { return nil }
    defer { free(resolved) }
    let canonical = String(cString: resolved)
    return canonical.isEmpty ? nil : canonical
  }

  /// Mirrors `MobileDownloadStore.validateFilename`: no empty, over-long,
  /// hidden, relative, separator or control-character names.
  static func validateFilename(_ filename: String) -> String? {
    guard !filename.isEmpty, filename.count <= maxFilenameLength else { return nil }
    guard filename != ".", filename != "..", !filename.hasPrefix(".") else { return nil }
    guard !filename.hasSuffix("."), !filename.hasSuffix(" ") else { return nil }
    var meaningful = false
    for scalar in filename.unicodeScalars {
      let value = scalar.value
      if value == 0x2F || value == 0x5C { return nil }
      if value == 0x00 || value < 0x20 || value == 0x7F { return nil }
      if value != 0x20 { meaningful = true }
    }
    return meaningful ? filename : nil
  }

  // MARK: - Document picker (main thread)

  private func present(prepared: PreparedExport, result: @escaping FlutterResult) {
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [self] in
        present(prepared: prepared, result: result)
      }
      return
    }
    guard UIApplication.shared.applicationState == .active else {
      fail(prepared.exportDirectory, result, code: "unavailable",
        message: "the app must be active to export a file")
      return
    }
    guard let presenter = Self.topViewController(), presenter.view.window != nil else {
      fail(prepared.exportDirectory, result, code: "unavailable",
        message: "no screen can present the export picker")
      return
    }
    guard presenter.presentedViewController == nil else {
      fail(prepared.exportDirectory, result, code: "busy",
        message: "another screen is already presented")
      return
    }
    let picker = UIDocumentPickerViewController(
      forExporting: [prepared.fileURL], asCopy: true)
    picker.delegate = self
    // Safety net for an interactive sheet dismissal, which is not guaranteed to
    // reach the picker delegate: finishing twice is a no-op because `pending`
    // is cleared by the first completion.
    picker.presentationController?.delegate = self
    pending = PendingExport(result: result, exportDirectory: prepared.exportDirectory)
    presenter.present(picker, animated: true) {
      // The presentation controller may be created during the transition.
      picker.presentationController?.delegate = self
    }
  }

  private func fail(
    _ exportDirectory: URL, _ result: @escaping FlutterResult, code: String,
    message: String
  ) {
    busy = false
    Self.removeExportDirectory(exportDirectory)
    result(FlutterError(code: code, message: message, details: nil))
  }

  private func finishPick(destination: URL?) {
    guard Thread.isMainThread else {
      DispatchQueue.main.async { [self] in
        finishPick(destination: destination)
      }
      return
    }
    let current = pending
    pending = nil
    busy = false
    guard let current = current else { return }
    Self.removeExportDirectory(current.exportDirectory)
    guard let destination = destination, !destination.path.isEmpty else {
      current.result(
        FlutterError(code: "cancelled", message: "export cancelled", details: nil))
      return
    }
    current.result(destination.path)
  }

  private static func removeExportDirectory(_ directory: URL) {
    // Best effort: the picker already copied the file (or the user cancelled),
    // so a leftover temporary directory only costs cache space.
    try? FileManager.default.removeItem(at: directory)
  }

  private static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let windows = scenes.flatMap { $0.windows }
    guard
      var controller = (windows.first(where: { $0.isKeyWindow }) ?? windows.first)?
        .rootViewController
    else { return nil }
    while let presented = controller.presentedViewController,
      !presented.isBeingDismissed
    {
      controller = presented
    }
    return controller
  }
}

extension MobileDownloadChannel: UIDocumentPickerDelegate {
  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    finishPick(destination: urls.first)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finishPick(destination: nil)
  }
}

extension MobileDownloadChannel: UIAdaptivePresentationControllerDelegate {
  func presentationControllerDidDismiss(
    _ presentationController: UIPresentationController
  ) {
    finishPick(destination: nil)
  }
}
