import CarPlay
import Flutter
import UIKit

// CarPlay für Jugendkompass: eigene Oberfläche (Audios, Kategorien, Videos als Ton).
//
// Die Inhalte und die Wiedergabe kommen aus der Flutter-App über den Kanal
// "jugendkompass/carplay" (lib/core/services/carplay_service.dart). Abgespielt wird mit
// demselben Player wie in der App (just_audio_background), daher zeigen Sperrbildschirm,
// Mini-Player und CarPlay "Now Playing" immer dasselbe.
//
// Die Flutter-Engine läuft schon ab application(_:didFinishLaunchingWithOptions:)
// (FlutterAppDelegate startet sie beim Registrieren der Plugins), also auch dann,
// wenn die App nur über CarPlay geöffnet wird und kein iPhone-Fenster existiert.
//
// Voraussetzung: Apple muss das Entitlement "com.apple.developer.carplay-audio" für die
// App-ID freigeben; erst dann gehört es in Runner.entitlements und die App erscheint im Auto.

final class CarPlayBridge: NSObject {
  static let shared = CarPlayBridge()

  private var channel: FlutterMethodChannel?

  /// Wird gerufen, wenn die App meldet, dass sich Inhalte oder die Sprache geändert haben.
  var onReload: (() -> Void)?

  func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "jugendkompass/carplay", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "reload":
        DispatchQueue.main.async { self?.onReload?() }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  /// Ruft eine Methode in Dart auf. Solange Dart beim Kaltstart noch nicht bereit ist
  /// (Handler noch nicht gesetzt), wird bis zu [attempts] Mal im Sekundentakt wiederholt.
  func invoke(_ method: String, _ arguments: Any? = nil, attempts: Int = 30,
              completion: @escaping (Any?) -> Void) {
    guard let channel = channel else {
      completion(nil)
      return
    }
    channel.invokeMethod(method, arguments: arguments) { [weak self] response in
      let notReady = (response as AnyObject?) === FlutterMethodNotImplemented
      if notReady && attempts > 1 {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
          self?.invoke(method, arguments, attempts: attempts - 1, completion: completion)
        }
        return
      }
      if notReady || response is FlutterError {
        completion(nil)
      } else {
        completion(response)
      }
    }
  }
}

// MARK: - Datenmodell

private struct CarPlayItem {
  let id: String
  let title: String
  let subtitle: String?
  let imageUrl: String?
  let category: String?

  init?(_ map: Any) {
    guard let map = map as? [String: Any],
          let id = map["id"] as? String,
          let title = map["title"] as? String else { return nil }
    self.id = id
    self.title = title
    subtitle = map["subtitle"] as? String
    imageUrl = map["image"] as? String
    category = map["category"] as? String
  }
}

private struct CarPlayLibrary {
  var audios: [CarPlayItem] = []
  var videos: [CarPlayItem] = []
  var labels: [String: String] = [:]

  init() {}

  init?(_ response: Any?) {
    guard let map = response as? [String: Any] else { return nil }
    audios = (map["audios"] as? [Any] ?? []).compactMap(CarPlayItem.init)
    videos = (map["videos"] as? [Any] ?? []).compactMap(CarPlayItem.init)
    labels = map["labels"] as? [String: String] ?? [:]
  }

  func label(_ key: String, _ fallback: String) -> String {
    let value = labels[key]?.trimmingCharacters(in: .whitespaces) ?? ""
    return value.isEmpty ? fallback : value
  }
}

// MARK: - Bilder

private final class CarPlayImageLoader {
  static let shared = CarPlayImageLoader()

  private let cache = NSCache<NSString, UIImage>()
  private let session: URLSession = {
    let config = URLSessionConfiguration.default
    config.requestCachePolicy = .returnCacheDataElseLoad
    config.timeoutIntervalForRequest = 15
    return URLSession(configuration: config)
  }()

  func load(_ urlString: String?, size: CGSize, completion: @escaping (UIImage) -> Void) {
    guard let urlString = urlString, let url = URL(string: urlString) else { return }
    let key = "\(urlString)#\(Int(size.width))" as NSString
    if let cached = cache.object(forKey: key) {
      completion(cached)
      return
    }
    session.dataTask(with: url) { [weak self] data, _, _ in
      guard let data = data, let image = UIImage(data: data) else {
        // Verkleinerte Fassung nicht verfügbar: Original laden
        if let original = Self.original(of: urlString) {
          self?.load(original, size: size, completion: completion)
        }
        return
      }
      let scaled = Self.aspectFill(image, to: size)
      self?.cache.setObject(scaled, forKey: key)
      DispatchQueue.main.async { completion(scaled) }
    }.resume()
  }

  private static func original(of url: String) -> String? {
    guard url.contains("/storage/v1/render/image/public/") else { return nil }
    let path = url.replacingOccurrences(of: "/storage/v1/render/image/public/",
                                        with: "/storage/v1/object/public/")
    return path.components(separatedBy: "?").first
  }

  private static func aspectFill(_ image: UIImage, to size: CGSize) -> UIImage {
    guard size.width > 0, size.height > 0, image.size.width > 0, image.size.height > 0 else {
      return image
    }
    let scale = max(size.width / image.size.width, size.height / image.size.height)
    let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let origin = CGPoint(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2)
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 3
    return UIGraphicsImageRenderer(size: size, format: format).image { _ in
      UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 6).addClip()
      image.draw(in: CGRect(origin: origin, size: drawn))
    }
  }
}

// MARK: - Szene

final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
  private var interfaceController: CPInterfaceController?
  private var library = CarPlayLibrary()
  private var isLoading = false
  private var reloadAgain = false
  private var loadedAt: Date?

  private let audiosTemplate = CPListTemplate(title: "Audios", sections: [])
  private let categoriesTemplate = CPListTemplate(title: "Kategorien", sections: [])
  private let videosTemplate = CPListTemplate(title: "Videos", sections: [])

  func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                didConnect interfaceController: CPInterfaceController) {
    self.interfaceController = interfaceController

    audiosTemplate.tabImage = UIImage(systemName: "headphones")
    categoriesTemplate.tabImage = UIImage(systemName: "square.grid.2x2")
    videosTemplate.tabImage = UIImage(systemName: "play.rectangle")
    for template in [audiosTemplate, categoriesTemplate, videosTemplate] {
      template.emptyViewTitleVariants = ["Jugendkompass"]
      template.emptyViewSubtitleVariants = ["…"]
    }

    let tabs = CPTabBarTemplate(templates: [audiosTemplate, categoriesTemplate, videosTemplate])
    interfaceController.setRootTemplate(tabs, animated: false, completion: nil)

    CarPlayBridge.shared.onReload = { [weak self] in self?.reload() }
    reload()
  }

  func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                didDisconnectInterfaceController interfaceController: CPInterfaceController) {
    self.interfaceController = nil
    CarPlayBridge.shared.onReload = nil
  }

  /// Wieder im Vordergrund: nach 10 Minuten neue Inhalte holen.
  func sceneDidBecomeActive(_ scene: UIScene) {
    guard let loadedAt = loadedAt, Date().timeIntervalSince(loadedAt) > 600 else { return }
    reload()
  }

  // MARK: Laden

  private func reload() {
    guard !isLoading else {
      // z. B. Sprache während des Ladens gewechselt: danach noch einmal laden
      reloadAgain = true
      return
    }
    isLoading = true
    CarPlayBridge.shared.invoke("library") { [weak self] response in
      DispatchQueue.main.async {
        guard let self = self else { return }
        self.isLoading = false
        if self.reloadAgain {
          self.reloadAgain = false
          self.reload()
          return
        }
        self.loadedAt = Date()
        if let library = CarPlayLibrary(response) {
          self.library = library
          self.render()
        } else {
          self.renderError()
        }
      }
    }
  }

  private func render() {
    let audiosTitle = library.label("audios", "Audios")
    let categoriesTitle = library.label("categories", "Kategorien")
    let videosTitle = library.label("videos", "Videos")
    let empty = library.label("empty", "Noch keine Inhalte")

    audiosTemplate.tabTitle = audiosTitle
    categoriesTemplate.tabTitle = categoriesTitle
    videosTemplate.tabTitle = videosTitle

    audiosTemplate.updateSections([section(library.audios, kind: "audio")])
    videosTemplate.updateSections([section(library.videos, kind: "video")])
    categoriesTemplate.updateSections([categoriesSection()])

    for template in [audiosTemplate, categoriesTemplate, videosTemplate] {
      template.emptyViewTitleVariants = [empty]
      template.emptyViewSubtitleVariants = []
    }
  }

  private func renderError() {
    let title = library.label("error", "Keine Verbindung")
    let reload = library.label("reload", "Tippen zum Neuladen")
    for template in [audiosTemplate, categoriesTemplate, videosTemplate] {
      let item = CPListItem(text: title, detailText: reload,
                            image: UIImage(systemName: "arrow.clockwise"))
      item.handler = { [weak self] _, completion in
        self?.reload()
        completion()
      }
      template.updateSections([CPListSection(items: [item])])
    }
  }

  // MARK: Listen

  private func section(_ items: [CarPlayItem], kind: String) -> CPListSection {
    let limited = Array(items.prefix(CPListTemplate.maximumItemCount))
    let listItems: [CPListItem] = limited.enumerated().map { index, entry in
      let item = CPListItem(text: entry.title, detailText: entry.subtitle,
                            image: UIImage(systemName: kind == "video" ? "play.rectangle.fill" : "waveform"))
      CarPlayImageLoader.shared.load(entry.imageUrl, size: CPListItem.maximumImageSize) { [weak item] image in
        item?.setImage(image)
      }
      item.handler = { [weak self] _, completion in
        self?.play(kind: kind, items: limited, index: index, completion: completion)
      }
      return item
    }
    return CPListSection(items: listItems)
  }

  private func categoriesSection() -> CPListSection {
    var order: [String] = []
    var grouped: [String: [CarPlayItem]] = [:]
    let other = library.label("other", "Weitere")
    for audio in library.audios {
      let name = (audio.category?.isEmpty == false) ? audio.category! : other
      if grouped[name] == nil { order.append(name) }
      grouped[name, default: []].append(audio)
    }
    let items: [CPListItem] = order.prefix(CPListTemplate.maximumItemCount).map { name in
      let audios = grouped[name] ?? []
      let item = CPListItem(text: name, detailText: "\(audios.count) \(library.label("audios", "Audios"))")
      item.accessoryType = .disclosureIndicator
      item.setImage(UIImage(systemName: "folder"))
      item.handler = { [weak self] _, completion in
        guard let self = self else { return completion() }
        let template = CPListTemplate(title: name, sections: [self.section(audios, kind: "audio")])
        self.interfaceController?.pushTemplate(template, animated: true) { _, _ in completion() }
      }
      return item
    }
    return CPListSection(items: items)
  }

  // MARK: Abspielen

  private func play(kind: String, items: [CarPlayItem], index: Int, completion: @escaping () -> Void) {
    // Ab dem gewählten Eintrag weiterspielen (die nächsten aus derselben Liste folgen).
    let ids = items[index...].prefix(25).map { $0.id }
    CarPlayBridge.shared.invoke("play", ["kind": kind, "ids": Array(ids)], attempts: 10) { [weak self] response in
      DispatchQueue.main.async {
        completion()
        guard let self = self, let controller = self.interfaceController else { return }
        if (response as? Bool) == true {
          self.showNowPlaying(controller)
        } else {
          self.showAlert(self.library.label("play_error", "Wiedergabe nicht möglich"), on: controller)
        }
      }
    }
  }

  private func showNowPlaying(_ controller: CPInterfaceController) {
    let nowPlaying = CPNowPlayingTemplate.shared
    if controller.topTemplate === nowPlaying { return }
    if controller.templates.contains(where: { $0 === nowPlaying }) {
      controller.pop(to: nowPlaying, animated: true, completion: nil)
    } else {
      controller.pushTemplate(nowPlaying, animated: true, completion: nil)
    }
  }

  private func showAlert(_ message: String, on controller: CPInterfaceController) {
    let ok = CPAlertAction(title: "OK", style: .cancel) { [weak controller] _ in
      controller?.dismissTemplate(animated: true, completion: nil)
    }
    controller.presentTemplate(CPAlertTemplate(titleVariants: [message], actions: [ok]),
                               animated: true, completion: nil)
  }
}
