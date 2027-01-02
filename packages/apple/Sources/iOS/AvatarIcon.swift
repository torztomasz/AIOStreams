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

    /// Whichever of black and white stands out more on the accent.
    var letterColor: UIColor {
      let linear = accent.map { value in
        let share = value / 255
        return share <= 0.04 ? share / 12.92 : pow((share + 0.055) / 1.055, 2.4)
      }
      guard linear.count == 3 else { return .white }
      return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2] > 0.18 ? .black : .white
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
    photo = address.flatMap(LastPhoto.read)
    guard let address, let url = URL(string: address) else { return }
    loading = Task { [weak self] in
      guard let (data, _) = try? await URLSession.shared.data(from: url), !Task.isCancelled,
        let photo = UIImage(data: data)
      else { return }
      self?.photo = photo
      self?.draw()
      LastPhoto.write(photo, of: address)
    }
  }

  private func draw() {
    guard let look else { return }
    let whole = CGRect(x: 0, y: 0, width: Self.side, height: Self.side)
    image = UIGraphicsImageRenderer(bounds: whole).image { context in
      // Room for the ring only while there is one.
      let circle = look.progress == nil ? whole : whole.insetBy(dx: Self.ringWidth * 1.6, dy: Self.ringWidth * 1.6)
      context.cgContext.saveGState()
      UIBezierPath(ovalIn: circle).addClip()
      look.color.setFill()
      UIRectFill(circle)
      if let photo {
        // Darkened, for a picture that is partly clear.
        UIColor(white: 0, alpha: 0.7).setFill()
        UIRectFillUsingBlendMode(circle, .normal)
        photo.draw(in: filling(circle, with: photo.size))
      } else {
        drawLetter(look, in: circle)
      }
      context.cgContext.restoreGState()
      if let progress = look.progress { drawRing(progress, look.color, in: whole) }
    }.withRenderingMode(.alwaysOriginal)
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
      attributes: [.font: UIFont.systemFont(ofSize: circle.height * 0.5, weight: .semibold), .foregroundColor: look.letterColor])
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

/// The picture last shown, to be there before the server is asked for it again.
private enum LastPhoto {
  private static let (addressKey, photoKey) = ("avatar-address", "avatar-photo")
  /// The icon's, as sharp as any screen shows it.
  private static let side = 84.0

  static func read(_ address: String) -> UIImage? {
    guard UserDefaults.standard.string(forKey: addressKey) == address else { return nil }
    return UserDefaults.standard.data(forKey: photoKey).flatMap(UIImage.init(data:))
  }

  static func write(_ photo: UIImage, of address: String) {
    let scale = side / max(1, min(photo.size.width, photo.size.height))
    let size = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
    UserDefaults.standard.set(photo.preparingThumbnail(of: size)?.pngData(), forKey: photoKey)
    UserDefaults.standard.set(address, forKey: addressKey)
  }
}
