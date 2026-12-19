import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let windowScene = scene as? UIWindowScene {
      windowScene.windows.forEach { $0.backgroundColor = .white }
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
