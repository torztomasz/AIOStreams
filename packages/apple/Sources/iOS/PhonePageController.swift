import UIKit

final class PhonePageController: PageController {
  private lazy var fullScreen = FullScreen(bridge: bridge, controller: self)
  private lazy var screenShape = ScreenShape(bridge: bridge, controller: self)
  private lazy var levels = Levels(bridge: bridge, view: view)
  private lazy var voice = VoiceSearch(bridge: bridge)
  private lazy var backSwipe = BackSwipe(bridge: bridge, view: view)

  private lazy var nativeBar: (any Channel)? = {
    guard #available(iOS 26.0, *) else { return nil }
    return NativeBar(bridge: bridge)
  }()

  override var channels: [Channel] {
    super.channels + [
      fullScreen, screenShape, levels, voice, Haptics(), SavedFiles(controller: self),
      DownloadChannel(bridge: bridge, queue: .shared),
    ] + (nativeBar.map { [$0] } ?? [])
  }

  override var facts: Message {
    super.facts.merging(["voice": voice.isAvailable, "nativeNav": nativeBar != nil]) { $1 }
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    backSwipe.start()
    if #available(iOS 26.0, *) { (nativeBar as? NativeBar)?.start(in: self) }
    engine.hostChanged = { DownloadQueue.shared.engineChanged(to: $0) }
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    screenShape.follow()
    fullScreen.follow()
  }

  override func appLeft() {
    super.appLeft()
    levels.release()
    voice.cancel()
  }

  override var prefersStatusBarHidden: Bool { fullScreen.isOn }
  override var prefersHomeIndicatorAutoHidden: Bool { fullScreen.isOn }
  override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
  override var supportedInterfaceOrientations: UIInterfaceOrientationMask { fullScreen.orientations }
  /// The first swipe off the top or bottom of a video is more likely for its brightness or volume.
  override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { fullScreen.isOn ? [.top, .bottom] : [] }
}
