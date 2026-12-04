import Flutter
import UIKit

/// The screen Flutter draws the app into (Main.storyboard uses it).
///
/// It does one thing more than Flutter's own: it starts with white status bar
/// icons, to suit the green launch screen. Flutter can only choose the icons
/// once its code runs, a moment after this screen first appears. Without this,
/// the icons would blink black for a moment in light mode.
class GardenGuideViewController: FlutterViewController {
  override var preferredStatusBarStyle: UIStatusBarStyle {
    let flutterChoice = super.preferredStatusBarStyle
    // Flutter only ever chooses white (.lightContent) or dark (.darkContent)
    // icons, so .default means it hasn't chosen yet (see lib/app/splash.dart).
    return flutterChoice == .default ? .lightContent : flutterChoice
  }
}
