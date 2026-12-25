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
  }
}
