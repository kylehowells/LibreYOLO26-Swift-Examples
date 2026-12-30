import LibreYOLO26

#if os(iOS)
  import UIKit
  typealias PlatformView = UIView
  typealias Ink = UIColor
  typealias Typeface = UIFont
#else
  import AppKit
  typealias PlatformView = NSView
  typealias Ink = NSColor
  typealias Typeface = NSFont
#endif

final class PreviewCanvas: PlatformView {
  var preview: Preview?
  var placeholder = "Choose a photo, video or camera"
  private let colors: [Ink] = [
    .systemMint, .systemOrange, .systemCyan, .systemPink, .systemYellow, .systemPurple,
    .systemGreen,
  ]
  #if os(macOS)
    override var isFlipped: Bool { true }
  #endif
  override func draw(_ rect: CGRect) {
    #if os(iOS)
      guard let c = UIGraphicsGetCurrentContext() else { return }
    #else
      guard let c = NSGraphicsContext.current?.cgContext else { return }
    #endif
    c.setFillColor(Ink.black.cgColor)
    c.fill(bounds)
    func text(_ s: String, _ size: CGFloat = 12) -> NSAttributedString {
      NSAttributedString(
        string: s,
        attributes: [
          .font: Typeface.systemFont(ofSize: size, weight: .semibold), .foregroundColor: Ink.white,
        ])
    }
    guard let preview else {
      let label = text(placeholder, 15)
      label.draw(at: CGPoint(x: bounds.midX - label.size().width / 2, y: bounds.midY - 8))
      return
    }
    let image = preview.image
    let scale = min(bounds.width / CGFloat(image.width), bounds.height / CGFloat(image.height))
    let w = CGFloat(image.width) * scale
    let h = CGFloat(image.height) * scale
    let frame = CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    let t = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: frame.minX, ty: frame.minY)
    // Core Graphics bitmaps have the opposite Y axis to the view.
    func bitmap(_ r: CGRect, _ draw: (CGRect) -> Void) {
      c.saveGState()
      c.translateBy(x: r.minX, y: r.maxY)
      c.scaleBy(x: 1, y: -1)
      draw(CGRect(origin: .zero, size: r.size))
      c.restoreGState()
    }
    bitmap(frame) { c.draw(image, in: $0) }
    func panel(_ r: CGRect) {
      c.setFillColor(Ink.black.withAlphaComponent(0.82).cgColor)
      c.addPath(CGPath(roundedRect: r, cornerWidth: 5, cornerHeight: 5, transform: nil))
      c.fillPath()
    }
    var tags: [(String, Float, CGPoint, Ink)] = []
    c.saveGState()
    c.clip(to: frame)
    c.setLineWidth(2)
    switch preview.overlay {
    case .boxes(let objects):
      for obj in objects.reversed() {
        let r = obj.boundingBox.rect.applying(t)
        let color = colors[obj.classID % colors.count]
        c.setStrokeColor(color.cgColor)
        c.stroke(r)
        tags.append((obj.label, obj.confidence, r.origin, color))
      }
    case .masks(let objects):
      for (i, pair) in objects.enumerated().reversed() {
        let (obj, mask) = pair
        guard let mask else { continue }
        let r = obj.mask.rect.applying(t)
        let color = colors[i % colors.count]
        bitmap(r) { rect in
          c.clip(to: rect, mask: mask)
          c.setFillColor(color.withAlphaComponent(0.55).cgColor)
          c.fill(rect)
        }
        tags.append((obj.label, obj.confidence, r.origin, color))
      }
    case .oriented(let objects):
      for obj in objects.reversed() {
        let color = colors[obj.classID % colors.count]
        let path = CGMutablePath()
        path.addLines(between: obj.boundingBox.corners.map { $0.applying(t) })
        path.closeSubpath()
        c.setStrokeColor(color.cgColor)
        c.addPath(path)
        c.strokePath()
        tags.append((obj.label, obj.confidence, path.boundingBox.origin, color))
      }
    case .poses(let poses):
      for (i, pose) in poses.enumerated() {
        let path = CGMutablePath()
        for (a, b) in BodyJoint.connections
        where pose[a].visibility > 0.5 && pose[b].visibility > 0.5 {
          path.move(to: pose[a].position.applying(t))
          path.addLine(to: pose[b].position.applying(t))
        }
        for (width, color) in [(5.0, Ink.black), (3.0, colors[i % colors.count])] {
          c.setLineWidth(width)
          c.setStrokeColor(color.cgColor)
          c.addPath(path)
          c.strokePath()
        }
        c.setLineWidth(1)
        c.setFillColor(Ink.white.cgColor)
        c.setStrokeColor(Ink.black.cgColor)
        for joint in BodyJoint.allCases where pose[joint].visibility > 0.5 {
          let p = pose[joint].position.applying(t)
          c.addEllipse(in: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6))
          c.drawPath(using: .fillStroke)
        }
      }
    case .ranking: break
    }
    var occupied: [CGRect] = []
    for (label, score, point, color) in tags.sorted(by: { $0.1 > $1.1 }) {
      let title = text("\(label)  \(Int(score*100))%")
      let width = title.size().width + 10
      let height = title.size().height + 6
      let r = CGRect(
        x: max(frame.minX, min(frame.maxX - width, point.x)),
        y: max(frame.minY, min(frame.maxY - height, point.y - height)), width: width, height: height
      )
      guard !occupied.contains(where: { $0.intersects(r) }) else { continue }
      occupied.append(r.insetBy(dx: -2, dy: -2))
      panel(r)
      c.setFillColor(color.cgColor)
      c.fill(CGRect(x: r.minX, y: r.minY + 2, width: 3, height: r.height - 4))
      title.draw(at: CGPoint(x: r.minX + 5, y: r.minY + 3))
    }
    c.restoreGState()
    if case .ranking(let results) = preview.overlay {
      let row = min(30, (bounds.height - 28) / CGFloat(max(results.count, 1)))
      let height = row * CGFloat(results.count) + 8
      let y = bounds.maxY - height - 10
      panel(CGRect(x: 10, y: y, width: bounds.width - 20, height: height))
      for (i, item) in results.enumerated() {
        let top = y + 6 + CGFloat(i) * row
        let score = text(String(format: "%.1f%%", item.confidence * 100))
        score.draw(at: CGPoint(x: bounds.maxX - 20 - score.size().width, y: top))
        text(item.label).draw(
          in: CGRect(x: 20, y: top, width: bounds.width - 48 - score.size().width, height: 16))
        c.setFillColor(Ink.systemMint.cgColor)
        c.fill(
          CGRect(
            x: 20, y: top + row - 6, width: (bounds.width - 40) * CGFloat(item.confidence),
            height: 3))
      }
    }
  }
}
