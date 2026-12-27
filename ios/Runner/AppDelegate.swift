import Flutter
import UIKit
import UserNotifications
import app_links

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    // CarPlay-Kanal an dieselbe Engine hängen, die die Plugins bekommen (läuft auch ohne iPhone-Fenster).
    if let registrar = self.registrar(forPlugin: "JugendkompassCarPlay") {
      CarPlayBridge.shared.attach(messenger: registrar.messenger())
    }
    // Lokale Mitteilungen (Bibelleseplan, Push bei offener App): sonst kommt das Antippen nicht an.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

/// Links that start the app: with scenes they arrive only here, app_links does
/// not see them. (While the app runs, app_links gets them itself.)
@objc class MainSceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let url = connectionOptions.urlContexts.first?.url
      ?? connectionOptions.userActivities.compactMap({ $0.webpageURL }).first {
      AppLinks.shared.handleLink(url: url)
    }
  }
}
