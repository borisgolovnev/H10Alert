import UIKit
import CoreMotion
import simd

/// A 3D gizmo that visualizes an accelerometer vector.
///
/// - Red / green / blue arrows grow and shrink from the origin with the X / Y / Z components.
/// - An orange arrow shows the resultant vector.
/// - Dashed "staircase" lines show how the components add up to the tip.
/// - Faint rings mark the 1 g sphere, so you can see at a glance whether |a| ≈ 1 g.
/// - Drag to orbit the camera, double-tap to reset it.
///
/// Usage:
/// ```swift
/// let gizmo = AccelerometerGizmoView()
/// gizmo.smoothing = 0.6
/// view.addSubview(gizmo)
///
/// let motion = CMMotionManager()
/// motion.accelerometerUpdateInterval = 1.0 / 60.0
/// motion.startAccelerometerUpdates(to: .main) { [weak gizmo] data, _ in
///     guard let a = data?.acceleration else { return }
///     gizmo?.update(a)
/// }
/// ```
/// Device frame (CoreMotion): +X right, +Y toward the top edge, +Z out of the screen.
final class AccelerometerGizmoView: UIView {

    typealias V3 = SIMD3<Double>

    // MARK: - Public API

    /// Current vector, in `unitLabel` units (g by default).
    var acceleration: V3 = .zero { didSet { setNeedsDisplay() } }

    /// Value that maps to the full length of each axis.
    var maxMagnitude: Double = 1.0 { didSet { setNeedsDisplay() } }

    /// Low-pass factor used by `update(_:)`. 0 = no smoothing, 0.9 = very smooth.
    var smoothing: Double = 0.2

    var unitLabel = "g" { didSet { setNeedsDisplay() } }
    var showsReadout = false { didSet { setNeedsDisplay() } }
    var showsComponentPath = false { didSet { setNeedsDisplay() } }
    var showsReferenceRings = false { didSet { setNeedsDisplay() } }
    var isOrbitEnabled = true { didSet { pan.isEnabled = isOrbitEnabled } }

    /// Camera angles in radians. Positive pitch looks from above.
    var yaw: Double = AccelerometerGizmoView.defaultYaw { didSet { setNeedsDisplay() } }
    var pitch: Double = AccelerometerGizmoView.defaultPitch { didSet { setNeedsDisplay() } }

    /// Feed raw samples here; applies `smoothing`.
    func update(_ raw: V3) {
        acceleration = acceleration * smoothing + raw * (1 - smoothing)
    }

    func update(_ a: CMAcceleration) {
        update(V3(a.x, a.y, a.z))
    }
    
    func update(_ x:CGFloat, _ y:CGFloat, _ z:CGFloat) {
        update(V3(x, y, z))
    }

    func resetCamera() {
        yaw = Self.defaultYaw
        pitch = Self.defaultPitch
    }

    // MARK: - Setup

    private static let defaultYaw = -0.6
    private static let defaultPitch = 0.35

    private let axisColors: [UIColor] = [.systemRed, .systemGreen, .systemBlue]
    private let axisNames = ["X", "Y", "Z"]
    private let axisDirs: [V3] = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
    private let resultantColor = UIColor.systemOrange

    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        addGestureRecognizer(pan)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: 260, height: 260)
    }

    @objc private func handlePan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: self)
        g.setTranslation(.zero, in: self)
        yaw += Double(t.x) * 0.01
        pitch = min(max(pitch + Double(t.y) * 0.01, -1.5), 1.5)
    }

    @objc private func handleDoubleTap() {
        resetCamera()
    }

    // MARK: - Projection

    private struct Camera {
        let yaw: Double
        let pitch: Double
        let center: CGPoint
        let radius: CGFloat
        let distance = 6.0

        /// Returns the screen point and the depth (larger = closer to the viewer).
        func project(_ p: V3) -> (point: CGPoint, z: Double) {
            let cy = cos(yaw), sy = sin(yaw)
            let cp = cos(pitch), sp = sin(pitch)
            let x1 = p.x * cy + p.z * sy
            let z1 = -p.x * sy + p.z * cy
            let y2 = p.y * cp - z1 * sp
            let z2 = p.y * sp + z1 * cp
            let f = distance / (distance - z2)
            let pt = CGPoint(x: center.x + CGFloat(x1 * f) * radius,
                             y: center.y - CGFloat(y2 * f) * radius)
            return (pt, z2)
        }
    }

    // MARK: - Draw list

    private struct Item {
        enum Kind {
            case line(CGPoint, CGPoint, dashed: Bool)
            case arrow(CGPoint, CGPoint)
            case dot(CGPoint, radius: CGFloat)
            case text(String, CGPoint, UIFont)
        }
        var kind: Kind
        var depth: Double
        var color: UIColor
        var width: CGFloat
        var alpha: CGFloat
    }

    /// Depth cue: things further away are slightly more transparent.
    private func fade(_ z: Double) -> CGFloat {
        let c = min(max(z, -1.2), 1.2)
        return CGFloat(0.55 + 0.45 * (c + 1.2) / 2.4)
    }

    /// Vector in axis-normalized units, uniformly scaled down if it overshoots the gizmo.
    private var normalizedVector: V3 {
        var v = acceleration / maxMagnitude
        let m = max(abs(v.x), abs(v.y), abs(v.z))
        let limit = 1.25
        if m > limit { v *= limit / m }
        return v
    }

    // MARK: - Drawing

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        let side = min(bounds.width, bounds.height)
        let cam = Camera(yaw: yaw, pitch: pitch,
                         center: CGPoint(x: bounds.midX, y: bounds.midY),
                         radius: side / 2 * 0.68)
        var items: [Item] = []

        func line(_ p: V3, _ q: V3, _ color: UIColor, width: CGFloat = 1,
                  alpha: CGFloat = 1, dashed: Bool = false, arrow: Bool = false) {
            let a = cam.project(p), b = cam.project(q)
            let z = (a.z + b.z) / 2
            let kind: Item.Kind = arrow ? .arrow(a.point, b.point)
                                        : .line(a.point, b.point, dashed: dashed)
            items.append(Item(kind: kind, depth: z, color: color, width: width, alpha: alpha * fade(z)))
        }

        func dot(_ p: V3, radius: CGFloat, _ color: UIColor, alpha: CGFloat = 1) {
            let a = cam.project(p)
            items.append(Item(kind: .dot(a.point, radius: radius), depth: a.z + 0.01,
                              color: color, width: 0, alpha: alpha * fade(a.z)))
        }

        func text(_ s: String, _ p: V3, _ color: UIColor, font: UIFont) {
            let a = cam.project(p)
            items.append(Item(kind: .text(s, a.point, font), depth: a.z,
                              color: color, width: 0, alpha: fade(a.z)))
        }

        // 1. Reference rings at 1 unit (e.g. 1 g), tinted by the axis they circle around.
        if showsReferenceRings {
            let r = 1.0 / maxMagnitude
            let n = 72
            func ringPoint(_ plane: Int, _ t: Double) -> V3 {
                let c = cos(t) * r, s = sin(t) * r
                switch plane {
                case 0:  return [c, s, 0]   // XY plane, normal Z
                case 1:  return [0, c, s]   // YZ plane, normal X
                default: return [s, 0, c]   // XZ plane, normal Y
                }
            }
            let ringColors: [UIColor] = [.systemBlue, .systemRed, .systemGreen]
            for plane in 0..<3 {
                for i in 0..<n {
                    let t0 = 2 * Double.pi * Double(i) / Double(n)
                    let t1 = 2 * Double.pi * Double(i + 1) / Double(n)
                    line(ringPoint(plane, t0), ringPoint(plane, t1), ringColors[plane],
                         width: 1, alpha: 0.28)
                }
            }
        }

        // 2. Reference axes with 1-unit tick dots and labels.
        for i in 0..<3 {
            let e = axisDirs[i]
            line(-e, e, .secondaryLabel, width: 1, alpha: 0.35)
            if showsReferenceRings {
                let t = 1.0 / maxMagnitude
                dot(e * t, radius: 2, .secondaryLabel, alpha: 0.6)
                dot(-e * t, radius: 2, .secondaryLabel, alpha: 0.6)
            }
            text(axisNames[i], e * 1.18, axisColors[i],
                 font: .systemFont(ofSize: 13, weight: .bold))
        }

        // 3. Live vector.
        let v = normalizedVector

        if showsComponentPath {
            let p1 = V3(v.x, 0, 0)
            let p2 = V3(v.x, v.y, 0)
            let p3 = v
            line(p1, p2, axisColors[1], width: 1.5, alpha: 0.7, dashed: true)
            line(p2, p3, axisColors[2], width: 1.5, alpha: 0.7, dashed: true)
        }

        for i in 0..<3 {
            line(.zero, axisDirs[i] * v[i], axisColors[i], width: 3, arrow: true)
        }

        //line(.zero, v, resultantColor, width: 4, arrow: true)
        //dot(v, radius: 5, resultantColor)
        //dot(.zero, radius: 3, .label, alpha: 0.8)

        // Painter's algorithm: far to near.
        items.sort { $0.depth < $1.depth }

        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for item in items { render(item, in: ctx) }

        if showsReadout { drawReadout() }
    }

    private func render(_ item: Item, in ctx: CGContext) {
        let color = item.color.resolvedColor(with: traitCollection).withAlphaComponent(item.alpha)
        ctx.setStrokeColor(color.cgColor)
        ctx.setFillColor(color.cgColor)
        ctx.setLineWidth(item.width)
        ctx.setLineDash(phase: 0, lengths: [])

        switch item.kind {
        case .line(let a, let b, let dashed):
            if dashed { ctx.setLineDash(phase: 0, lengths: [4, 5]) }
            ctx.move(to: a)
            ctx.addLine(to: b)
            ctx.strokePath()

        case .arrow(let a, let b):
            let dx = b.x - a.x, dy = b.y - a.y
            let len = hypot(dx, dy)
            guard len > 1 else { return }
            let ux = dx / len, uy = dy / len
            let head = min(len, max(9, item.width * 3.2))
            let base = CGPoint(x: b.x - ux * head, y: b.y - uy * head)

            ctx.move(to: a)
            ctx.addLine(to: base)
            ctx.strokePath()

            let half = head * 0.38
            ctx.move(to: b)
            ctx.addLine(to: CGPoint(x: base.x - uy * half, y: base.y + ux * half))
            ctx.addLine(to: CGPoint(x: base.x + uy * half, y: base.y - ux * half))
            ctx.closePath()
            ctx.fillPath()

        case .dot(let p, let r):
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))

        case .text(let s, let p, let font):
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            let ns = s as NSString
            let size = ns.size(withAttributes: attrs)
            ns.draw(at: CGPoint(x: p.x - size.width / 2, y: p.y - size.height / 2),
                    withAttributes: attrs)
        }
    }

    private func drawReadout() {
        let font = UIFont.monospacedSystemFont(ofSize: 13, weight: .semibold)
        let rows: [(String, UIColor)] = [
            ("X \(fmt(acceleration.x))", axisColors[0]),
            ("Y \(fmt(acceleration.y))", axisColors[1]),
            ("Z \(fmt(acceleration.z))", axisColors[2]),
            ("|a| " + String(format: "%.2f", simd_length(acceleration)) + " \(unitLabel)", resultantColor)
        ]
        var y: CGFloat = 10
        for (s, c) in rows {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: c.resolvedColor(with: traitCollection)
            ]
            (s as NSString).draw(at: CGPoint(x: 12, y: y), withAttributes: attrs)
            y += font.lineHeight + 2
        }
    }

    private func fmt(_ v: Double) -> String {
        String(format: "%+.2f", v)
    }
}
