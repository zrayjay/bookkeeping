import Flutter
import Photos
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var lastPasteboardChange = UIPasteboard.general.changeCount

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "bookkeeping/image",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      if call.method == "isCameraAvailable" {
        result(UIImagePickerController.isSourceTypeAvailable(.camera))
        return
      }
      guard call.method == "convertToJpeg" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let args = call.arguments as? [String: Any],
        let path = args["path"] as? String,
        let target = args["target"] as? String
      else {
        result(FlutterError(code: "bad_args", message: "缺少图片路径", details: nil))
        return
      }
      let quality = (args["quality"] as? NSNumber)?.doubleValue ?? 92
      DispatchQueue.global(qos: .userInitiated).async {
        guard let image = UIImage(contentsOfFile: path),
              let data = image.jpegData(compressionQuality: CGFloat(quality / 100.0))
        else {
          DispatchQueue.main.async {
            result(FlutterError(code: "convert_failed", message: "无法把图片转成 JPEG", details: nil))
          }
          return
        }
        do {
          try data.write(to: URL(fileURLWithPath: target), options: .atomic)
          DispatchQueue.main.async {
            result(target)
          }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "convert_failed", message: error.localizedDescription, details: nil))
          }
        }
      }
    }

    let shareChannel = FlutterMethodChannel(
      name: "bookkeeping/share",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    shareChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      switch call.method {
      case "takeSharedImages":
        result([String]())
      case "takePasteboardImage":
        result(self.takePasteboardImage())
      case "latestRecentImage":
        let args = call.arguments as? [String: Any]
        let maxAgeMs = (args?["maxAgeMs"] as? NSNumber)?.doubleValue ?? 15 * 60 * 1000
        self.latestRecentImage(maxAgeMs: maxAgeMs, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func takePasteboardImage() -> String? {
    let pasteboard = UIPasteboard.general
    guard pasteboard.changeCount != lastPasteboardChange else { return nil }
    lastPasteboardChange = pasteboard.changeCount
    guard pasteboard.hasImages, let image = pasteboard.image else { return nil }
    return writeTempJpeg(image, prefix: "paste")
  }

  private func latestRecentImage(maxAgeMs: Double, result: @escaping FlutterResult) {
    let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    let proceed = {
      DispatchQueue.global(qos: .userInitiated).async {
        let path = self.fetchLatestImage(maxAgeMs: maxAgeMs)
        DispatchQueue.main.async {
          result(path)
        }
      }
    }
    if status == .authorized || status == .limited {
      proceed()
      return
    }
    if status == .notDetermined {
      PHPhotoLibrary.requestAuthorization(for: .readWrite) { newStatus in
        if newStatus == .authorized || newStatus == .limited {
          proceed()
        } else {
          DispatchQueue.main.async { result(nil) }
        }
      }
      return
    }
    result(nil)
  }

  private func fetchLatestImage(maxAgeMs: Double) -> String? {
    let options = PHFetchOptions()
    options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
    options.fetchLimit = 1
    let assets = PHAsset.fetchAssets(with: .image, options: options)
    guard let asset = assets.firstObject, let created = asset.creationDate else { return nil }
    if Date().timeIntervalSince(created) * 1000 > maxAgeMs { return nil }
    let semaphore = DispatchSemaphore(value: 0)
    var image: UIImage?
    let request = PHImageRequestOptions()
    request.isSynchronous = true
    request.deliveryMode = .highQualityFormat
    PHImageManager.default().requestImage(
      for: asset,
      targetSize: PHImageManagerMaximumSize,
      contentMode: .aspectFit,
      options: request
    ) { value, _ in
      image = value
      semaphore.signal()
    }
    semaphore.wait()
    guard let image else { return nil }
    return writeTempJpeg(image, prefix: "latest")
  }

  private func writeTempJpeg(_ image: UIImage, prefix: String) -> String? {
    guard let data = image.jpegData(compressionQuality: 0.92) else { return nil }
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("\(prefix)-\(UUID().uuidString).jpg")
    do {
      try data.write(to: url, options: .atomic)
      return url.path
    } catch {
      return nil
    }
  }
}
