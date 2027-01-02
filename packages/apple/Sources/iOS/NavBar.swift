import UIKit

/// The system's own tab bar and Back over the page, which says what is on them and goes where they are tapped.
@available(iOS 26.0, *)
final class NavBar: NSObject, Channel {
  private let bridge: Bridge
  private let bar = UITabBarController()
  private let overlay = BarOnlyView()
  /// Unseen behind the account's tab: a tab has no menu, and only a button opens one by itself.
  private let menuButton = UIButton()
  private let avatar = AvatarIcon()
  private var account: UITab?
  /// Until the page has loaded, the bar is the one it last showed.
  private var hasHeard = false
  /// Where the page opened, as it will the next time.
  private var start: String?
  /// Tapped before there was a page to go anywhere.
  private var early: String?

  init(bridge: Bridge) {
    self.bridge = bridge
  }

  func start(in controller: UIViewController) {
    bar.delegate = self
    bar.mode = .tabBar
    // An iPad's would stand at the top, where the page leaves it no room.
    if controller.traitCollection.userInterfaceIdiom == .pad { bar.traitOverrides.horizontalSizeClass = .compact }
    bar.view.backgroundColor = .clear
    bar.view.tintColor = .white
    bar.overrideUserInterfaceStyle = .dark
    menuButton.overrideUserInterfaceStyle = .dark
    menuButton.showsMenuAsPrimaryAction = true
    // In the page's order, whichever way it opens.
    menuButton.preferredMenuElementOrder = .fixed
    menuButton.isAccessibilityElement = false
    avatar.changed = { [weak self] in self?.account?.image = $0 }

    controller.addChild(bar)
    overlay.bar = bar
    for (view, parent) in [(overlay, controller.view!), (bar.view!, overlay)] {
      view.frame = parent.bounds
      view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    }
    overlay.addSubview(menuButton)
    overlay.addSubview(bar.view)
    controller.view.addSubview(overlay)
    bar.didMove(toParent: controller)

    if let last = LastBar.read() { show(last) } else { bar.isTabBarHidden = true }
  }

  func take(_ type: String, _ message: Message) -> Bool {
    guard type == "nav-bar" else { return false }
    let told = message.object("bar")
    if !hasHeard { start = told?.text("current") }
    LastBar.write(told, on: start)
    if let told { show(told) }
    let isHidden = told?.flag("shown") != true
    showBack(told?.text("back"))
    if isHidden { menuButton.contextMenuInteraction?.dismissMenu() }
    if bar.isTabBarHidden != isHidden { bar.setTabBarHidden(isHidden, animated: true) }
    hasHeard = true
    if let early, told != nil {
      self.early = nil
      go(early)
    }
    return true
  }

  private func go(_ id: String) {
    if hasHeard { bridge.send(["type": "nav-go", "id": id]) } else { early = id }
  }

  private func show(_ told: Message) {
    guard let account = told.object("account"), let you = account.object("tab").flatMap(Place.init) else { return }
    show(places(told.list("tabs")) + [you], isNamed: told.flag("named") ?? true)
    let direction = told.flag("rtl") == true ? UITraitEnvironmentLayoutDirection.rightToLeft : .leftToRight
    bar.traitOverrides.layoutDirection = direction
    // A menu follows the window's.
    bar.view.window?.traitOverrides.layoutDirection = direction
    if early == nil, let current = told.text("current"),
      let tab = bar.tabs.first(where: { $0.place == current }) ?? self.account, bar.selectedTab !== tab {
      bar.selectedTab = tab
    }
    let user = account.text("user") ?? ""
    avatar.show(
      .init(
        address: account.text("avatar"), letter: user.prefix(1).uppercased(),
        accent: (account.list("accent") as? [Double]) ?? [], progress: account.number("progress")))
    menuButton.menu = UIMenu(
      title: [user, account.text("server") ?? ""].filter { !$0.isEmpty }.joined(separator: "\n"),
      children: (account.list("menu") ?? []).map { places($0 as? [Any]) }.filter { !$0.isEmpty }.map {
        section($0, current: told.text("current"), downloaded: account.number("progress"))
      })
  }

  private func show(_ places: [Place], isNamed: Bool) {
    if bar.tabs.map(\.place) != places.map(\.id) {
      bar.tabs = places.map(\.tab)
      account = bar.tabs.last
      account?.image = avatar.image
    }
    for (tab, place) in zip(bar.tabs, places) {
      let title = isNamed ? place.name : ""
      if tab.title != title { tab.title = title }
      tab.image?.accessibilityLabel = place.name
    }
  }

  private func section(_ places: [Place], current: String?, downloaded: Double?) -> UIMenu {
    UIMenu(options: .displayInline, children: places.map { place in
      let action = UIAction(title: place.name, image: place.symbol, state: place.id == current ? .on : .off) {
        [weak self] _ in self?.go(place.id)
      }
      if place.id == "downloads" { action.subtitle = downloaded?.formatted(.percent.precision(.fractionLength(0))) }
      return action
    })
  }

  /// The page that is open keeps its own way back; the system only draws the button for it.
  private func showBack(_ name: String?) {
    for tab in bar.tabs {
      guard let pages = tab.viewController as? Pages else { continue }
      let back = tab === bar.selectedTab ? name : nil
      pages.showBack(back.map { name in
        UIAction(title: name) { [weak self] _ in self?.go("back") }
      })
    }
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
    if let place = tab.place { go(place) }
    return true
  }
}

@available(iOS 26.0, *)
private struct Place {
  let id: String
  let name: String

  init?(_ message: Message) {
    guard let id = message.text("id"), let name = message.text("name") else { return nil }
    self.id = id
    self.name = name
  }

  var symbol: UIImage? { UIImage(systemName: Self.symbols[id] ?? "circle") }

  /// The system sets search apart from the rest.
  var tab: UITab {
    let tab: UITab
    if id == "search" {
      let search = UISearchTab { _ in Pages() }
      search.automaticallyActivatesSearch = false
      tab = search
    } else {
      tab = UITab(title: name, image: symbol, identifier: id) { _ in Pages() }
    }
    tab.userInfo = id
    return tab
  }

  private static let symbols = [
    "home": "house", "discover": "safari", "search": "magnifyingglass", "favourites": "heart", "live": "tv",
    "calendar": "calendar", "activity": "clock.arrow.circlepath", "playlists": "list.bullet", "party": "person.2",
    "downloads": "arrow.down.circle", "settings": "gearshape", "switch-user": "arrow.left.arrow.right",
  ]
}

/// The bar as the page last showed it, to be there from the app's first frame.
private enum LastBar {
  private static let key = "nav-bar"

  static func read() -> Message? { UserDefaults.standard.string(forKey: key).flatMap(Json.read) }

  static func write(_ told: Message?, on start: String?) {
    guard var told, var account = told.object("account") else { return UserDefaults.standard.removeObject(forKey: key) }
    told["current"] = start
    account["progress"] = nil
    told["account"] = account
    UserDefaults.standard.set(Json.write(told), forKey: key)
  }
}

@available(iOS 26.0, *)
extension UITab {
  /// A search tab has an identifier of its own.
  fileprivate var place: String? { userInfo as? String }
}

/// Leaves the page every touch that isn't on the bar, which is no part of `tabBar` where it stands in a column, or on Back.
@available(iOS 26.0, *)
private final class BarOnlyView: UIView {
  weak var bar: UITabBarController?

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard let bar, let hit = super.hitTest(point, with: event), let pages = bar.selectedViewController as? Pages else { return nil }
    guard let content = pages.topViewController?.viewIfLoaded, hit !== pages.navigationBar else { return nil }
    return hit.isDescendant(of: content) || content.isDescendant(of: hit) ? nil : hit
  }
}

/// A tab's pages, which the web view draws: one more of them is open while there is a Back to show.
@available(iOS 26.0, *)
private final class Pages: UINavigationController {
  init() {
    super.init(rootViewController: ClearController())
    interactivePopGestureRecognizer?.isEnabled = false
    interactiveContentPopGestureRecognizer?.isEnabled = false
  }

  required init?(coder: NSCoder) { nil }

  func showBack(_ action: UIAction?) {
    guard (action != nil) != (viewControllers.count > 1) else { return }
    guard let action else { return _ = popToRootViewController(animated: true) }
    let page = ClearController()
    page.navigationItem.backAction = action
    pushViewController(page, animated: true)
  }
}

private final class ClearController: UIViewController {
  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .clear
  }
}
