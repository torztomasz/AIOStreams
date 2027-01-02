import UIKit

/// The user's picture as a tab's icon, or their first letter, ringed with how far their downloads are.
@MainActor final class AvatarIcon {
  private static let side = 28.0
  private static let ringWidth = 2.5

  var changed: (UIImage) -> Void = { _ in }
  private(set) var image = UIImage()
  private var look: Look?
  private var photo: UIImage?
  private var loading: Task<Void, Never>?

  struct Look: Equatable {
    let address: String?
    let letter: String
    /// Red, green and blue, up to 255.
    let accent: [Double]
    let progress: Double?

    var color: UIColor {
      guard accent.count == 3 else { return .systemIndigo }
      return UIColor(red: accent[0] / 255, green: accent[1] / 255, blue: accent[2] / 255, alpha: 1)
    }
  }

  func show(_ next: Look) {
    guard next != look else { return }
    if next.address != look?.address { load(next.address) }
    look = next
    draw()
  }

  private func load(_ address: String?) {
    loading?.cancel()
    photo = nil
    guard let url = address.flatMap(URL.init(string:)) else { return }
    loading = Task { [weak self] in
      guard let (data, _) = try? await URLSession.shared.data(from: url), !Task.isCancelled,
        let photo = UIImage(data: data)
      else { return }
      self?.photo = photo
      self?.draw()
    }
  }

  private func draw() {
    guard let look else { return }
    let whole = CGRect(x: 0, y: 0, width: Self.side, height: Self.side)
    let label = image.accessibilityLabel
    image = UIGraphicsImageRenderer(bounds: whole).image { context in
      // Room for the ring only while there is one.
      let circle = look.progress == nil ? whole : whole.insetBy(dx: Self.ringWidth * 1.6, dy: Self.ringWidth * 1.6)
      context.cgContext.saveGState()
      UIBezierPath(ovalIn: circle).addClip()
      // Shows through a picture that is partly clear.
      look.color.withAlphaComponent(photo == nil ? 1 : 0.3).setFill()
      UIRectFill(circle)
      if let photo { photo.draw(in: filling(circle, with: photo.size)) } else { drawLetter(look, in: circle) }
      context.cgContext.restoreGState()
      if let progress = look.progress { drawRing(progress, look.color, in: whole) }
    }.withRenderingMode(.alwaysOriginal)
    image.accessibilityLabel = label
    changed(image)
  }

  private func filling(_ circle: CGRect, with size: CGSize) -> CGRect {
    let scale = max(circle.width / max(size.width, 1), circle.height / max(size.height, 1))
    let (width, height) = (size.width * scale, size.height * scale)
    return CGRect(x: circle.midX - width / 2, y: circle.midY - height / 2, width: width, height: height)
  }

  private func drawLetter(_ look: Look, in circle: CGRect) {
    let letter = NSAttributedString(
      string: look.letter.isEmpty ? "?" : look.letter,
      attributes: [.font: UIFont.systemFont(ofSize: circle.height * 0.5, weight: .semibold), .foregroundColor: UIColor.white])
    let size = letter.size()
    letter.draw(at: CGPoint(x: circle.midX - size.width / 2, y: circle.midY - size.height / 2))
  }

  private func drawRing(_ progress: Double, _ color: UIColor, in whole: CGRect) {
    func arc(to share: Double, _ color: UIColor) {
      let ring = UIBezierPath(
        arcCenter: CGPoint(x: whole.midX, y: whole.midY), radius: (Self.side - Self.ringWidth) / 2,
        startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * share, clockwise: true)
      ring.lineWidth = Self.ringWidth
      ring.lineCapStyle = .round
      color.setStroke()
      ring.stroke()
    }
    arc(to: 1, .white.withAlphaComponent(0.25))
    if progress > 0 { arc(to: min(progress, 1), color) }
  }
}
