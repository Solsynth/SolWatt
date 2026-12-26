import Cocoa
import FlutterMacOS
import multiview_desktop

/// Registrar that restores the pre-multiview `view`/`viewController` contract.
///
/// `FlutterEngineRegistrar.view` resolves view identifier 0, but once
/// `enableMultiView()` is active the engine registers the first
/// `FlutterViewController` under identifier 1 (identifiers start at 1 in the
/// initializer and are incremented in `addViewController:`). Every plugin that
/// reads `registrar.view` — including `irondash_engine_context`, which
/// `super_native_extensions` uses for context menus — therefore got nil.
private final class MainViewPluginRegistrar: NSObject, FlutterPluginRegistrar {
  private let base: FlutterPluginRegistrar
  private let mainView: NSView?
  private let mainViewController: NSViewController?

  init(
    base: FlutterPluginRegistrar,
    view: NSView?,
    viewController: NSViewController?
  ) {
    self.base = base
    self.mainView = view
    self.mainViewController = viewController
  }

  var engineIdentifier: Int64 { base.engineIdentifier }
  var messenger: FlutterBinaryMessenger { base.messenger }
  func valuePublished(byPlugin pluginKey: String) -> NSObject? {
    base.valuePublished(byPlugin: pluginKey)
  }
  var textures: FlutterTextureRegistry { base.textures }
  var view: NSView? { mainView ?? base.view }
  var viewController: NSViewController? { mainViewController ?? base.viewController }

  func addMethodCallDelegate(_ delegate: FlutterPlugin, channel: FlutterMethodChannel) {
    base.addMethodCallDelegate(delegate, channel: channel)
  }

  func addApplicationDelegate(_ delegate: FlutterAppLifecycleDelegate) {
    base.addApplicationDelegate(delegate)
  }

  func register(_ factory: FlutterPlatformViewFactory, withId factoryId: String) {
    base.register(factory, withId: factoryId)
  }

  func publish(_ value: NSObject) {
    base.publish(value)
  }

  func lookupKey(forAsset asset: String) -> String {
    base.lookupKey(forAsset: asset)
  }

  func lookupKey(forAsset asset: String, fromPackage package: String) -> String {
    base.lookupKey(forAsset: asset, fromPackage: package)
  }
}

/// Forwards plugin registration to the FlutterViewController's engine while
/// giving each registrar the main window's view.
private final class MainViewPluginRegistry: NSObject, FlutterPluginRegistry {
  private let base: FlutterPluginRegistry
  private let mainView: NSView?
  private let mainViewController: NSViewController?

  init(
    base: FlutterPluginRegistry,
    view: NSView?,
    viewController: NSViewController?
  ) {
    self.base = base
    self.mainView = view
    self.mainViewController = viewController
  }

  func registrar(forPlugin pluginKey: String) -> FlutterPluginRegistrar {
    MainViewPluginRegistrar(
      base: base.registrar(forPlugin: pluginKey),
      view: mainView,
      viewController: mainViewController
    )
  }

  func valuePublished(byPlugin pluginKey: String) -> NSObject? {
    base.valuePublished(byPlugin: pluginKey)
  }
}

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    // multiview_desktop owns the engine and every view. The engine is created
    // here explicitly (instead of by FlutterViewController) so the plugin can
    // attach per-window FlutterViews to it.
    let engine = FlutterEngine(
      name: "main_flutter_engine",
      project: nil,
      allowHeadlessExecution: true
    )
    MultiviewDesktopPlugin.prepareEngine(engine, window: self)

    let flutterViewController = FlutterViewController(
      engine: engine,
      nibName: nil,
      bundle: nil
    )
    flutterViewController.backgroundColor = .clear
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: false)

    // `enableMultiView()` leaves FlutterEngineRegistrar.view nil, and
    // FlutterViewController.view is a wrapper view rather than the inner
    // FlutterView that receives mouse events. Supply the inner FlutterView so
    // irondash/super_native_extensions (context menus, drag contexts) and
    // pickers resolve the same view AppKit delivers events to. See
    // MainViewPluginRegistrar.
    let mainFlutterView =
      (flutterViewController.value(forKey: "flutterView") as? NSView)
      ?? flutterViewController.view
    RegisterGeneratedPlugins(
      registry: MainViewPluginRegistry(
        base: flutterViewController,
        view: mainFlutterView,
        viewController: flutterViewController
      )
    )
    (NSApp.delegate as? AppDelegate)?.setupAppIconChannel(
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )

    super.awakeFromNib()
  }
}
