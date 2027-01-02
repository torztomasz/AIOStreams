import UIKit

/// The system's own tab bar and Back over the page, which says what is on them and goes where they are tapped.
@available(iOS 26.0, *)
final class NavBar: NSObject, Channel {
  private let bridge: Bridge
  private let bar = UITabBarController()
  private let overlay = BarOnlyView()
  /// Unseen behind the account's tab: a tab has no menu, and only a button opens one by itself.
  private let menuButton = UIButton()
  private let back = UIButton(configuration: .glass())
  private let avatar = AvatarIcon()
  private var account: UITab?
  /// As wide as the bar in a column.
  private static let backSide = 48.0

  init(bridge: Bridge) {
    self.bridge = bridge
  }

  func start(in controller: UIViewController) {
    bar.delegate = self
    bar.mode = .tabBar
    // An iPad's would stand at the top, where the page leaves it no room.
    if controller.traitCollection.userInterfaceIdiom == .pad { bar.traitOverrides.horizontalSizeClass = .compact }
    bar.isTabBarHidden = true
    bar.view.backgroundColor = .clear
    bar.view.tintColor = .white
    bar.overrideUserInterfaceStyle = .dark
    menuButton.overrideUserInterfaceStyle = .dark
    menuButton.showsMenuAsPrimaryAction = true
    // In the page's order, whichever way it opens.
    menuButton.preferredMenuElementOrder = .fixed
    menuButton.isAccessibilityElement = false
    back.overrideUserInterfaceStyle = .dark
    back.configuration?.image = UIImage(systemName: "chevron.backward")
    back.configuration?.cornerStyle = .capsule
    back.bounds.size = CGSize(width: Self.backSide, height: Self.backSide)
    back.alpha = 0
    back.addAction(UIAction { [bridge] _ in bridge.send(["type": "nav-go", "id": "back"]) }, for: .primaryActionTriggered)
    avatar.changed = { [weak self] in self?.account?.image = $0 }

    controller.addChild(bar)
    overlay.bar = bar
    overlay.back = back
    for (view, parent) in [(overlay, controller.view!), (bar.view!, overlay)] {
      view.frame = parent.bounds
      view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    }
    overlay.addSubview(menuButton)
    overlay.addSubview(bar.view)
    overlay.addSubview(back)
    controller.view.addSubview(overlay)
    bar.didMove(toParent: controller)
  }

  func take(_ type: String, _ message: Message) -> Bool {
    guard type == "nav-bar" else { return false }
    let told = message.object("bar")
    if let told { show(told) }
    let isHidden = told?.flag("shown") != true
    showBack(told?.object("back"))
    if isHidden { menuButton.contextMenuInteraction?.dismissMenu() }
    if bar.isTabBarHidden != isHidden { bar.setTabBarHidden(isHidden, animated: true) }
    return true
  }

  private func show(_ told: Message) {
    guard let account = told.object("account"), let you = account.object("tab").flatMap(Place.init) else { return }
    show(places(told.list("tabs")) + [you], isNamed: told.flag("named") ?? true)
    bar.tabBar.semanticContentAttribute = told.flag("rtl") == true ? .forceRightToLeft : .unspecified
    if let current = told.text("current").flatMap(bar.tab(forIdentifier:)), bar.selectedTab !== current {
      bar.selectedTab = current
    }
    let user = account.text("user") ?? ""
    avatar.show(
      .init(
        address: account.text("avatar"), letter: user.prefix(1).uppercased(),
        accent: (account.list("accent") as? [Double]) ?? [], progress: account.number("progress")))
    menuButton.menu = menu(
      (account.list("menu") ?? []).map { places($0 as? [Any]) }, user: user, server: account.text("server") ?? "")
  }

  private func show(_ places: [Place], isNamed: Bool) {
    if bar.tabs.map(\.identifier) != places.map(\.id) {
      bar.tabs = places.map { place in
        UITab(title: place.name, image: place.symbol, identifier: place.id) { _ in ClearController() }
      }
      account = bar.tabs.last
      account?.image = avatar.image
    }
    for (tab, place) in zip(bar.tabs, places) {
      let title = isNamed ? place.name : ""
      if tab.title != title { tab.title = title }
      tab.image?.accessibilityLabel = place.name
    }
  }

  private func menu(_ groups: [[Place]], user: String, server: String) -> UIMenu {
    let sections = groups.filter { !$0.isEmpty }.map { group in
      UIMenu(options: .displayInline, children: group.map { place in
        UIAction(title: place.name, image: place.symbol) { [bridge] _ in bridge.send(["type": "nav-go", "id": place.id]) }
      })
    }
    return UIMenu(title: [user, server].filter { !$0.isEmpty }.joined(separator: "\n"), children: sections)
  }

  private func showBack(_ told: Message?) {
    if let told, let x = told.number("x"), let y = told.number("y") {
      // The system's column is not quite in the middle of the page's.
      let column = told.flag("inColumn") == true ? account?.frame(in: overlay)?.midX : nil
      UIView.performWithoutAnimation { back.center = CGPoint(x: column ?? x, y: y) }
      back.accessibilityLabel = told.text("name")
    }
    let alpha = told == nil ? 0.0 : 1
    guard back.alpha != alpha else { return }
    UIView.animate(withDuration: 0.2) { [back] in back.alpha = alpha }
  }

  private func openMenu(from tab: UITab) {
    guard let place = tab.frame(in: overlay) else { return }
    menuButton.frame = place
    menuButton.performPrimaryAction()
  }

  private func places(_ list: [Any]?) -> [Place] {
    (list ?? []).compactMap { ($0 as? Message).flatMap(Place.init) }
  }
}

@available(iOS 26.0, *)
extension NavBar: UITabBarControllerDelegate {
  func tabBarController(_ controller: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
    if tab === account {
      openMenu(from: tab)
      return false
    }
    bridge.send(["type": "nav-go", "id": tab.identifier])
    return true
  }
}

private struct Place {
  let id: String
  let name: String

  init?(_ message: Message) {
    guard let id = message.text("id"), let name = message.text("name") else { return nil }
    self.id = id
    self.name = name
  }

  var symbol: UIImage? { UIImage(systemName: Self.symbols[id] ?? "circle") }

  private static let symbols = [
    "home": "house", "discover": "safari", "search": "magnifyingglass", "favourites": "heart", "live": "tv",
    "calendar": "calendar", "activity": "clock.arrow.circlepath", "playlists": "list.bullet", "party": "person.2",
    "downloads": "arrow.down.circle", "settings": "gearshape", "switch-user": "arrow.left.arrow.right",
  ]
}

/// Leaves the page every touch that isn't on the bar, which is no part of `tabBar` where it stands in a column, or on Back.
@available(iOS 26.0, *)
private final class BarOnlyView: UIView {
  weak var bar: UITabBarController?
  weak var back: UIView?

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard let bar, let back, let hit = super.hitTest(point, with: event) else { return nil }
    if hit.isDescendant(of: back) { return hit }
    guard !bar.isTabBarHidden, let content = bar.selectedViewController?.viewIfLoaded else { return nil }
    return hit.isDescendant(of: content) || content.isDescendant(of: hit) ? nil : hit
  }
}

private final class ClearController: UIViewController {
  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .clear
  }
}
