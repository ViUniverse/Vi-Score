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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Glass") {
      registrar.register(GlassFactory(messenger: registrar.messenger()), withId: "vi_score/glass")
    }
  }
}

/// Kính Liquid Glass thật của iOS 26, đặt dưới nút do Flutter vẽ.
private final class GlassFactory: NSObject, FlutterPlatformViewFactory {
  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  private let messenger: FlutterBinaryMessenger

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect, viewIdentifier id: Int64, arguments: Any?
  ) -> FlutterPlatformView {
    let channel = FlutterMethodChannel(name: "vi_score/glass/\(id)", binaryMessenger: messenger)
    return GlassView(arguments: arguments, channel: channel)
  }
}

private final class GlassView: NSObject, FlutterPlatformView {
  init(arguments: Any?, channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
    effectView.isUserInteractionEnabled = false
    apply(arguments)
    channel.setMethodCallHandler { [weak self] call, result in
      UIView.animate(withDuration: 0.32) { self?.apply(call.arguments) }
      result(nil)
    }
  }

  private let channel: FlutterMethodChannel
  private let effectView = UIVisualEffectView()

  func view() -> UIView { effectView }

  private func apply(_ arguments: Any?) {
    guard #available(iOS 26.0, *), let values = arguments as? [String: Any] else { return }
    let glass = UIGlassEffect(style: .regular)
    if let argb = (values["color"] as? NSNumber)?.uint32Value {
      glass.tintColor = UIColor(
        red: CGFloat(argb >> 16 & 0xFF) / 255, green: CGFloat(argb >> 8 & 0xFF) / 255,
        blue: CGFloat(argb & 0xFF) / 255, alpha: CGFloat(argb >> 24) / 255)
    }
    effectView.overrideUserInterfaceStyle = values["dark"] as? Bool == true ? .dark : .light
    effectView.cornerConfiguration = .corners(
      radius: .fixed((values["radius"] as? NSNumber)?.doubleValue ?? 0))
    effectView.effect = glass
  }
}
