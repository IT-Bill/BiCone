import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private let bookmarkKey = "downloadDirectoryBookmark"
  private var scopedDirectory: URL?

  override func awakeFromNib() {
    let controller = FlutterViewController()
    let windowFrame = frame
    contentViewController = controller
    setFrame(windowFrame, display: true)
    RegisterGeneratedPlugins(registry: controller)

    let messenger = controller.engine.binaryMessenger
    FlutterMethodChannel(name: "cn.itbill.bicone/media_muxer", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "mergeStreams" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard let args = call.arguments as? [String: String],
              let video = args["videoPath"], let audio = args["audioPath"],
              let output = args["outputPath"] else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing stream paths", details: nil))
          return
        }
        StreamMerger.mergeStreams(videoPath: video, audioPath: audio, outputPath: output) { error in
          if let error = error {
            result(FlutterError(code: "MERGE_FAILED", message: error.localizedDescription, details: nil))
          } else {
            result(nil)
          }
        }
      }

    FlutterMethodChannel(name: "cn.itbill.bicone/mac_files", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        guard let self = self else { result(nil); return }
        switch call.method {
        case "chooseDirectory":
          let panel = NSOpenPanel()
          panel.canChooseDirectories = true
          panel.canChooseFiles = false
          panel.canCreateDirectories = true
          panel.allowsMultipleSelection = false
          panel.prompt = "选择下载文件夹"
          panel.directoryURL = self.scopedDirectory
          panel.beginSheetModal(for: self) { response in
            guard response == .OK, let url = panel.url else { result(nil); return }
            do {
              let data = try url.bookmarkData(options: .withSecurityScope,
                                              includingResourceValuesForKeys: nil, relativeTo: nil)
              let path = try self.activateBookmark(data)
              UserDefaults.standard.set(data, forKey: self.bookmarkKey)
              result(path)
            } catch {
              // NSOpenPanel also grants access for this session. Keep the
              // selection usable if macOS cannot persist a bookmark.
              guard FileManager.default.isWritableFile(atPath: url.path) else {
                self.presentError(error)
                result(nil)
                return
              }
              UserDefaults.standard.removeObject(forKey: self.bookmarkKey)
              self.scopedDirectory?.stopAccessingSecurityScopedResource()
              self.scopedDirectory = nil
              result(url.path)
            }
          }
        case "restoreDirectory":
          guard let data = UserDefaults.standard.data(forKey: self.bookmarkKey) else {
            result(nil)
            return
          }
          // If the drive was disconnected, keep the bookmark for the next launch.
          result(try? self.activateBookmark(data))
        case "openFile":
          guard let path = call.arguments as? String else { result(false); return }
          let url = URL(fileURLWithPath: path)
          guard ["mp4", "flv", "dmg"].contains(url.pathExtension.lowercased()) else {
            result(false)
            return
          }
          result(NSWorkspace.shared.open(url))
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    super.awakeFromNib()
  }

  private func activateBookmark(_ data: Data) throws -> String {
    var stale = false
    let url = try URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI],
                      relativeTo: nil, bookmarkDataIsStale: &stale)
    guard url.startAccessingSecurityScopedResource() else {
      throw CocoaError(.fileReadNoPermission)
    }
    guard FileManager.default.isWritableFile(atPath: url.path) else {
      url.stopAccessingSecurityScopedResource()
      throw CocoaError(.fileWriteNoPermission)
    }
    if stale, let refreshed = try? url.bookmarkData(options: .withSecurityScope,
                                                  includingResourceValuesForKeys: nil, relativeTo: nil) {
      UserDefaults.standard.set(refreshed, forKey: bookmarkKey)
    }
    scopedDirectory?.stopAccessingSecurityScopedResource()
    scopedDirectory = url
    return url.path
  }

  deinit {
    scopedDirectory?.stopAccessingSecurityScopedResource()
  }
}
