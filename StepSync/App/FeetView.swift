import AVFoundation
import SwiftUI

/// The live picture of the feet. The side that moves lights up at once.
final class FeetView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    private var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    private let sides = [CAGradientLayer(), CAGradientLayer()]
    private let rings = [CAShapeLayer(), CAShapeLayer()]
    private let line = CALayer()
    private var divider: CGFloat = 0.5
    private var ratio: CGFloat = 16 / 9
    private var glow: [CGFloat] = [0, 0]
    private var toes = [CGPoint(x: 0.25, y: 0.5), CGPoint(x: 0.75, y: 0.5)]
    var colors = [UIColor.cyan, .systemPink] { didSet { paint() } }

    init(_ session: AVCaptureSession) {
        super.init(frame: .zero)
        preview.session = session
        preview.videoGravity = .resizeAspectFill
        backgroundColor = UIColor(white: 0.04, alpha: 1)
        for (i, s) in sides.enumerated() {
            s.startPoint = CGPoint(x: i == 0 ? 0 : 1, y: 0.5)
            s.endPoint = CGPoint(x: i == 0 ? 1 : 0, y: 0.5)
            s.opacity = 0
            layer.addSublayer(s)
        }
        line.backgroundColor = UIColor.white.withAlphaComponent(0.55).cgColor
        layer.addSublayer(line)
        for r in rings {
            r.path = UIBezierPath(ovalIn: CGRect(x: -30, y: -30, width: 60, height: 60)).cgPath
            r.fillColor = nil
            r.lineWidth = 5
            r.opacity = 0
            layer.addSublayer(r)
        }
        paint()
    }
    required init?(coder: NSCoder) { fatalError() }
    private func paint() {
        for i in 0...1 {
            sides[i].colors = [colors[i].withAlphaComponent(0.85).cgColor, colors[i].withAlphaComponent(0.12).cgColor]
            rings[i].strokeColor = colors[i].cgColor
            rings[i].shadowColor = colors[i].cgColor
            rings[i].shadowOpacity = 1
            rings[i].shadowRadius = 9
            rings[i].shadowOffset = .zero
        }
    }

    /// From the whole camera picture, which fills this view, to a point in it.
    private func place(_ p: CGPoint) -> CGPoint {
        let scale = max(bounds.width, bounds.height / ratio)
        return CGPoint(x: bounds.midX + (p.x - 0.5) * scale, y: bounds.midY + (p.y - 0.5) * scale * ratio)
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        arrange()
    }
    private func arrange() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let x = place(CGPoint(x: divider, y: 0.5)).x
        sides[0].frame = CGRect(x: 0, y: 0, width: max(0, x), height: bounds.height)
        sides[1].frame = CGRect(x: x, y: 0, width: max(0, bounds.width - x), height: bounds.height)
        line.frame = CGRect(x: x - 1, y: 0, width: 2, height: bounds.height)
        for i in 0...1 {
            sides[i].opacity = Float(glow[i])
            rings[i].position = place(toes[i])
        }
        CATransaction.commit()
    }

    func update(_ r: FeetCamera.Reading) {
        divider += (CGFloat(r.divider) - divider) * 0.25
        for i in 0...1 {
            let f = r.result.feet[i], want = f.moving ? min(0.75, 0.3 + CGFloat(f.level) / 22) : 0
            glow[i] += (want - glow[i]) * (want > glow[i] ? 0.6 : 0.14)
            toes[i] = CGPoint(x: r.toes[i].x, y: r.toes[i].y)
        }
        arrange()
    }
    private func pulse(_ i: Int, _ size: CGFloat, _ time: Double) {
        let grow = CABasicAnimation(keyPath: "transform.scale"), fade = CABasicAnimation(keyPath: "opacity"), group = CAAnimationGroup()
        (grow.fromValue, grow.toValue) = (0.5, size)
        (fade.fromValue, fade.toValue) = (1, 0)
        group.animations = [grow, fade]
        group.duration = time
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        rings[i].add(group, forKey: "pulse")
    }
    func step(_ i: Int) { pulse(i, 1.1, 0.3) }
    func hit(_ i: Int, _ j: Judgement) { pulse(i, j == .perfect ? 2.4 : 1.8, 0.5) }
}

struct FeetPreview: UIViewRepresentable {
    let game: Game
    func makeUIView(context: Context) -> FeetView {
        let v = FeetView(game.camera.session)
        let look = game.plan.song.world.look
        v.colors = [look.left, look.right].map { UIColor(Color($0)) }
        game.feetView = v
        return v
    }
    func updateUIView(_ v: FeetView, context: Context) { game.feetView = v }
}

extension Color {
    /// From the linear colors of the 3D scene, which can be brighter than white.
    init(_ c: Color3) {
        let top = max(1, max(c.x, max(c.y, c.z)))
        self.init(.sRGBLinear, red: Double(c.x / top), green: Double(c.y / top), blue: Double(c.z / top))
    }
}
