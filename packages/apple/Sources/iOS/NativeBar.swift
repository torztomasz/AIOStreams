import UIKit

/// The system's own tab bar over the page, which says what is on it and goes where it is tapped.
@available(iOS 26.0, *)
final class NativeBar: NSObject, Channel {
  private let bridge: Bridge
  private let bar = UITabBarController()
  private let overlay = TapThrough()
  private var told: [[String]] = []
  private var current: String?

  init(bridge: Bridge) {
    self.bridge = bridge
  }

  func start(in controller: UIViewController) {
    bar.delegate = self
    // The page has the sidebars and the top bars.
    bar.mode = .tabBar
    bar.isTabBarHidden = true
    bar.view.backgroundColor = .clear
    bar.view.tintColor = .white
    bar.overrideUserInterfaceStyle = .dark
    controller.addChild(bar)
    overlay.bar = bar
    overlay.frame = controller.view.bounds
    overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    bar.view.frame = overlay.bounds
    bar.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    overlay.addSubview(bar.view)
    controller.view.addSubview(overlay)
    bar.didMove(toParent: controller)
  }

  func take(_ type: String, _ message: Message) -> Bool {
    guard type == "nav-bar" else { return false }
    if let tabs = message.list("tabs") as? [Message] { show(tabs) }
    current = message.text("current")
    select()
    let isHidden = message.flag("shown") != true
    if bar.isTabBarHidden != isHidden { bar.setTabBarHidden(isHidden, animated: true) }
    return true
  }

  private func show(_ tabs: [Message]) {
    let next = tabs.map { [$0.text("id") ?? "", $0.text("name") ?? ""] }
    guard next != told else { return }
    told = next
    bar.tabs = next.map { tab in
      UITab(title: tab[1], image: UIImage(systemName: Self.symbols[tab[0]] ?? "circle"), identifier: tab[0]) { _ in
        ClearController()
      }
    }
  }

  private func select() {
    guard let current, let tab = bar.tab(forIdentifier: current), bar.selectedTab !== tab else { return }
    bar.selectedTab = tab
  }

  private static let symbols = [
    "home": "house", "discover": "safari", "search": "magnifyingglass", "favourites": "heart",
    "account": "person.crop.circle",
  ]
}

@available(iOS 26.0, *)
extension NativeBar: UITabBarControllerDelegate {
  func tabBarController(_ controller: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
    bridge.send(["type": "nav-tab", "id": tab.identifier])
    // Its menu opens over the page that stays.
    return tab.identifier != "account"
  }
}

/// Leaves the page every touch that isn't on the bar, which is no part of `tabBar` where it stands in a column.
@available(iOS 26.0, *)
private final class TapThrough: UIView {
  weak var bar: UITabBarController?

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard let bar, !bar.isTabBarHidden, let hit = super.hitTest(point, with: event) else { return nil }
    guard let content = bar.selectedViewController?.viewIfLoaded else { return nil }
    return hit.isDescendant(of: content) || content.isDescendant(of: hit) ? nil : hit
  }
}

private final class ClearController: UIViewController {
  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .clear
    view.isOpaque = false
  }
}
