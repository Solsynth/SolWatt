import Cocoa
import FlutterMacOS

/// Bridges runtime app icon switching on macOS over the
/// `dev.solsynth.solarwatt/app_icon` channel.
///
/// macOS has no public alternate-icon API (`UIApplication.setAlternateIconName`
/// is iOS-only), so this swaps the Dock icon for the running session via
/// `NSApp.applicationIconImage` and asks `NSWorkspace.setIcon` to persist the
/// choice at the system level. That persistence write is best-effort — it
/// returns `false` for sandboxed bundles, which cover both Debug builds and
/// Mac App Store releases — so the choice is also stored in `UserDefaults` and
/// re-applied on the next launch by `applyPersistedIconIfNeeded()`.
///
/// `NSImage(named:)` resolves the alternate `.icon` documents
/// (`AppIcon-Cuite`, `AppIcon-Legacy`) the same way it would resolve an asset
/// catalog entry: each Icon Composer `.icon` bundle is a target resource
/// (`../ios/SolWatt/AppIcon-*.icon`), so actool emits its renditions into
/// `Assets.car` under the document name.
final class AppIconChannel {
  static let channelName = "dev.solsynth.solarwatt/app_icon"
  static let storedIconNameKey = "app_icon_name"

  private init() {}

  static func install(binaryMessenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: binaryMessenger
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getIconState":
        result([
          "supported": true,
          "current": UserDefaults.standard.string(
            forKey: storedIconNameKey
          ) as Any,
        ])
      case "setAlternateIcon":
        guard let arguments = call.arguments as? [String: Any] else {
          result(FlutterError(
            code: "INVALID_ARGUMENTS",
            message: "Expected a payload with an optional `name` string.",
            details: nil
          ))
          return
        }
        let name = arguments["name"] as? String
        applyIcon(name: name)
        if let name {
          UserDefaults.standard.set(name, forKey: storedIconNameKey)
        } else {
          UserDefaults.standard.removeObject(forKey: storedIconNameKey)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Re-applies the persisted icon choice on launch. No-op when the user
  /// never switched away from the default. Belt-and-suspenders: the icon is
  /// already persisted system-wide by `NSWorkspace.setIcon`, so this only
  /// re-syncs the running session's Dock tile.
  static func applyPersistedIconIfNeeded() {
    guard let name = UserDefaults.standard.string(forKey: storedIconNameKey) else {
      return
    }
    applyIcon(name: name)
  }

  private static func applyIcon(name: String?) {
    let bundlePath = Bundle.main.bundlePath
    if let name, let image = NSImage(named: name) {
      NSApp.applicationIconImage = image
      // Persist at the system level (Finder icon database) so the Dock and
      // Finder keep showing the alternate icon on later launches without
      // re-applying here. Returns false when the bundle is not writable.
      if !NSWorkspace.shared.setIcon(image, forFile: bundlePath, options: []) {
        NSLog("[AppIcon] failed to persist alternate icon: %@", name)
      }
      NSLog("[AppIcon] applied alternate icon: %@", name)
    } else {
      // `applicationIconImage` is null-resettable: nil restores the app's
      // default icon for the running session. Passing nil to `setIcon`
      // removes the custom icon so the bundle default returns.
      NSApp.applicationIconImage = nil
      NSWorkspace.shared.setIcon(nil, forFile: bundlePath, options: [])
      if name != nil {
        NSLog("[AppIcon] icon not found in bundle: %@", name!)
      }
    }
  }
}
