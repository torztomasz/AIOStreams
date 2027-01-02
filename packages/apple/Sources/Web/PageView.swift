import Renderer

/// The renderer's view, which takes each new size once the system has laid everything out. It commits what is on the
/// screen as it does, which amid a layout frees what the system still works on, and has the renderer start again
/// inside itself: a phone folded as it turns crashed or hung by either.
final class PageView: RendererView {
  private var isWaiting = false

  override func layoutSubviews() {
    takeShapeNext()
  }

  override func safeAreaInsetsDidChange() {
    takeShapeNext()
  }

  private func takeShapeNext() {
    guard !isWaiting else { return }
    isWaiting = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      // First, for a size that comes while this one is taken.
      isWaiting = false
      takeShape()
    }
  }

  private func takeShape() {
    super.layoutSubviews()
    super.safeAreaInsetsDidChange()
  }
}
