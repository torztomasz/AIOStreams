import UIKit

/// The system's own tab bar and Back over the page, which says what is on them and goes where they are tapped.
@available(iOS 26.0, *)
final class NavBar: NSObject, Channel {
  private let bridge: Bridge
  private let bar = UITabBarController()
  private let overlay = BarOnlyView()
  /// Takes the touches on the account's tab, unseen behind it: a tab has no menu, and only a button opens one by itself.
  private let menuButton = UIButton()
  private let avatar = AvatarIcon()
  private var account: UITab?
  /// Until the page has loaded, the bar is the one it last showed.
  private var hasHeard = false
  /// Where the page opened, as it will the next time.
  private var start: String?
  /// Not where it asks who is there, or has a sidebar.
  private var opensWithBar = false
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
      parent.addSubview(view)
      // Autoresizing drifts as a phone folds while it turns.
      view.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
        view.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
        view.topAnchor.constraint(equalTo: parent.topAnchor),
        view.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
      ])
    }
    overlay.insertSubview(menuButton, belowSubview: bar.view)
    overlay.button = { [weak self] in self?.buttonOverAccount() }
    bar.didMove(toParent: controller)

    let last = LastBar.read()
    if let last { show(last) }
    bar.isTabBarHidden = last == nil
  }

  func take(_ type: String, _ message: Message) -> Bool {
    guard type == "nav-bar" else { return false }
    let told = message.object("bar")
    if !hasHeard {
      start = told?.text("current")
      opensWithBar = told != nil
    }
    let isHidden = told?.flag("shown") != true
    LastBar.write(opensWithBar ? told : nil, on: start)
    if let told { show(told) }
    showBack(told?.text("back"), closes: told?.flag("closes") == true)
    if isHidden { menuButton.contextMenuInteraction?.dismissMenu() }
    if bar.isTabBarHidden != isHidden { bar.setTabBarHidden(isHidden, animated: true) }
    hasHeard = true
    if let early {
      self.early = nil
      if told != nil { go(early) }
    }
    return true
  }

  private func go(_ id: String) {
    if hasHeard { bridge.send(["type": "nav-go", "id": id]) } else { early = id }
  }

  private func show(_ told: Message) {
    guard let account = told.object("account"), let you = account.object("tab").flatMap(Place.init) else { return }
    let direction = told.flag("rtl") == true ? UITraitEnvironmentLayoutDirection.rightToLeft : .leftToRight
    bar.traitOverrides.layoutDirection = direction
    show(places(told.list("tabs")) + [you])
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
      title: [user, account.text("server") ?? ""].filter { !$0.isEmpty }.joined(separator: " · "),
      children: (account.list("menu") ?? []).map { places($0 as? [Any]) }.filter { !$0.isEmpty }.map {
        section($0, current: told.text("current"), downloaded: account.number("progress"), in: direction)
      })
  }

  private func show(_ places: [Place]) {
    if bar.tabs.map(\.place) != places.map(\.id) {
      let open = bar.selectedTab?.place
      bar.tabs = places.map(\.tab)
      account = bar.tabs.last
      // A page that is no tab of its own names none to select.
      if let tab = bar.tabs.first(where: { $0.place == open }) { bar.selectedTab = tab }
      account?.image = avatar.image
    }
    for (tab, place) in zip(bar.tabs, places) {
      if tab.title != place.name { tab.title = place.name }
    }
  }

  private func section(_ places: [Place], current: String?, downloaded: Double?, in direction: UITraitEnvironmentLayoutDirection) -> UIMenu {
    UIMenu(options: .displayInline, children: places.map { place in
      let action = UIAction(title: place.name, image: place.symbol(in: direction), state: place.id == current ? .on : .off) {
        [weak self] _ in self?.go(place.id)
      }
      if place.id == "downloads" { action.subtitle = downloaded?.formatted(.percent.precision(.fractionLength(0))) }
      return action
    })
  }

  /// The page that is open keeps its own way back, and a sheet over it its way out; the system only draws the button for it.
  private func showBack(_ name: String?, closes: Bool) {
    for tab in bar.tabs {
      guard let pages = tab.viewController as? Pages else { continue }
      let back = tab === bar.selectedTab ? name : nil
      pages.showBack(back.map { name in
        UIAction(title: name) { [weak self] _ in self?.go("back") }
      })
      pages.showClose(closes && tab === bar.selectedTab ? UIAction { [weak self] _ in self?.go("close") } : nil)
    }
  }

  private func buttonOverAccount() -> UIButton? {
    guard !bar.isTabBarHidden, let place = account?.frame(in: overlay) else { return nil }
    menuButton.frame = place
    return menuButton
  }

  private func places(_ list: [Any]?) -> [Place] {
    (list ?? []).compactMap { ($0 as? Message).flatMap(Place.init) }
  }
}

@available(iOS 26.0, *)
extension NavBar: UITabBarControllerDelegate {
  func tabBarController(_ controller: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
    if tab === account {
      // VoiceOver and a keyboard come by here; a finger lands on the button.
      buttonOverAccount()?.performPrimaryAction()
      return false
    }
    guard let place = tab.userInfo as? Place else { return true }
    go(place.id)
    // The page beneath stays the one that is open.
    return !place.isSheet
  }
}

@available(iOS 26.0, *)
private struct Place {
  let id: String
  let name: String
  let isSheet: Bool

  init?(_ message: Message) {
    guard let id = message.text("id"), let name = message.text("name") else { return nil }
    self.id = id
    self.name = name
    isSheet = message.flag("sheet") == true
  }

  /// A list's dots change sides with the page's direction.
  func symbol(in direction: UITraitEnvironmentLayoutDirection = .unspecified) -> UIImage? {
    UIImage(systemName: Self.symbols[id] ?? "circle", compatibleWith: UITraitCollection(layoutDirection: direction))
  }

  var tab: UITab {
    let tab: UITab
    if id == "search" {
      let search = UISearchTab { _ in Pages() }
      // Has the system set it apart.
      search.automaticallyActivatesSearch = true
      tab = search
    } else {
      tab = UITab(title: name, image: symbol(), identifier: id) { _ in Pages() }
    }
    tab.userInfo = self
    return tab
  }

  private static let symbols = [
    "home": "house", "discover": "square.grid.2x2", "search": "magnifyingglass", "favourites": "heart", "live": "tv",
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
  fileprivate var place: String? { (userInfo as? Place)?.id }
}

/// Leaves the page every touch that isn't on the bar, which is no part of `tabBar` where it stands in a column, or on Back.
@available(iOS 26.0, *)
private final class BarOnlyView: UIView {
  weak var bar: UITabBarController?
  /// The account's button, where its tab is now.
  var button: () -> UIButton? = { nil }

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard let bar, let hit = super.hitTest(point, with: event), let pages = bar.selectedViewController as? Pages else { return nil }
    guard let content = pages.topViewController?.viewIfLoaded, hit !== pages.navigationBar else { return nil }
    if let button = button(), button.frame.contains(point) { return button }
    return hit.isDescendant(of: content) || content.isDescendant(of: hit) ? nil : hit
  }
}

/// A tab's pages, which the web view draws: one more of them is open while there is a Back to show.
@available(iOS 26.0, *)
private final class Pages: UINavigationController {
  private var back: UIAction?
  private var close: UIBarButtonItem?

  init() {
    super.init(rootViewController: ClearController())
    delegate = self
    interactivePopGestureRecognizer?.isEnabled = false
    interactiveContentPopGestureRecognizer?.isEnabled = false
  }

  required init?(coder: NSCoder) { nil }

  func showBack(_ action: UIAction?) {
    back = action
    turn()
  }

  func showClose(_ action: UIAction?) {
    if (close == nil) == (action == nil) { return }
    close = action.map { UIBarButtonItem(systemItem: .close, primaryAction: $0) }
    for page in viewControllers { page.navigationItem.setRightBarButton(close, animated: view.window != nil) }
  }

  private func turn() {
    // One begun during another is lost.
    if let transitionCoordinator {
      transitionCoordinator.animate(alongsideTransition: nil) { [weak self] _ in
        DispatchQueue.main.async { self?.turn() }
      }
      return
    }
    let isSeen = view.window != nil
    let isBack = viewControllers.count > 1
    guard let action = back else {
      if isBack { super.popToViewController(viewControllers[0], animated: isSeen) }
      return
    }
    // Its name alone changes, with the language.
    if isBack, topViewController?.navigationItem.backAction?.title == action.title { return }
    // Names the page before in the list a long press on Back opens; the button itself keeps to its arrow.
    viewControllers[0].navigationItem.backButtonTitle = action.title
    viewControllers[0].navigationItem.backButtonDisplayMode = .minimal
    let page = isBack ? viewControllers[1] : ClearController()
    page.navigationItem.backAction = action
    page.navigationItem.rightBarButtonItem = close
    if !isBack { pushViewController(page, animated: isSeen) }
  }

  /// Only what that list leads to comes by here: going back too.
  override func popToViewController(_ page: UIViewController, animated: Bool) -> [UIViewController]? {
    topViewController?.navigationItem.backAction?.performWithSender(nil, target: nil)
    return nil
  }
}

@available(iOS 26.0, *)
extension Pages: UINavigationControllerDelegate {
  func navigationController(
    _ controller: UINavigationController, animationControllerFor operation: UINavigationController.Operation,
    from: UIViewController, to: UIViewController
  ) -> (any UIViewControllerAnimatedTransitioning)? { UnseenTurn() }
}

/// Only Back comes and goes: the system's own turn would sweep its shade over the page, which has turned by itself.
private final class UnseenTurn: NSObject, UIViewControllerAnimatedTransitioning {
  func transitionDuration(using context: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0.15 }

  func animateTransition(using context: any UIViewControllerContextTransitioning) {
    guard let page = context.view(forKey: .to) else { return context.completeTransition(false) }
    page.frame = context.containerView.bounds
    context.containerView.addSubview(page)
    DispatchQueue.main.asyncAfter(deadline: .now() + transitionDuration(using: context)) {
      context.completeTransition(true)
    }
  }
}

private final class ClearController: UIViewController {
  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .clear
  }
}
