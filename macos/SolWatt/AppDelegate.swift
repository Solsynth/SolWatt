import Cocoa
import FlutterMacOS
import multiview_desktop

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationWillFinishLaunching(_ notification: Notification) {
    super.applicationWillFinishLaunching(notification)
    // `applicationDidFinishLaunching` is not reliably delivered to the
    // Flutter macOS embedder delegate, so re-apply the persisted icon choice
    // here instead (runs before the Dock shows the app).
    AppIconChannel.applyPersistedIconIfNeeded()
  }

  func setupAppIconChannel(binaryMessenger: FlutterBinaryMessenger) {
    AppIconChannel.install(binaryMessenger: binaryMessenger)
  }

  // Let multiview_desktop own the process lifetime: the main window may be
  // hidden while secondary windows stay open, and closing the last window
  // must follow the Dart `closeAppAfterLastWindowClosed` setting.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return MultiviewDesktopPlugin.applicationShouldTerminateAfterLastWindowClosed()
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationShouldTerminate(_ sender: NSApplication)
    -> NSApplication.TerminateReply
  {
    return MultiviewDesktopPlugin.applicationShouldTerminate(sender)
  }

  override func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
    return MultiviewDesktopPlugin.applicationDockMenu(sender)
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool)
    -> Bool
  {
    if MultiviewDesktopPlugin.applicationShouldHandleReopen(
      sender,
      hasVisibleWindows: flag
    ) {
      return true
    }
    return super.applicationShouldHandleReopen(sender, hasVisibleWindows: flag)
  }
}
