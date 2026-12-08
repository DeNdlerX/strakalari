import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // The window hides to the menu-bar tray; the tray's Quit ends the app.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
