import AppKit

/// The little things that fly about.
enum Bit: Hashable, CaseIterable { case star, heart, note, bubble, square, glow, paw, ring, dot, snow, puff, drop
    func image(_ colour: UInt32, size s: CGFloat, scale: CGFloat) -> CGImage {
        picture(CGSize(width: s, height: s), scale: scale) { g in
            g.translateBy(x: s / 2, y: s / 2); let r = s / 2; g.setFillColor(rgb(colour)); g.setStrokeColor(rgb(colour)); g.setLineCap(.round); g.setLineJoin(.round)
            switch self {
            case .star: g.addPath(PointerArt.star(r, 0.26, 4)); g.fillPath(); g.setFillColor(rgb(0xFFFFFF, 0.85)); g.addPath(PointerArt.star(r * 0.55, 0.26, 4)); g.fillPath()
            case .heart:
                let p = CGMutablePath(); p.move(to: CGPoint(x: 0, y: -r * 0.85)); p.addCurve(to: CGPoint(x: 0, y: r * 0.45), control1: CGPoint(x: -r * 1.7, y: r * 0.25), control2: CGPoint(x: -r * 0.55, y: r * 1.25)); p.addCurve(to: CGPoint(x: 0, y: -r * 0.85), control1: CGPoint(x: r * 0.55, y: r * 1.25), control2: CGPoint(x: r * 1.7, y: r * 0.25))
                g.addPath(p); g.fillPath(); g.setFillColor(rgb(0xFFFFFF, 0.6)); g.fillEllipse(in: CGRect(x: -r * 0.55, y: r * 0.18, width: r * 0.34, height: r * 0.34))
            case .note:
                for (c, w) in [(0xFFFFFF, s * 0.26), (colour, s * 0.13)] as [(UInt32, CGFloat)] { g.setStrokeColor(rgb(c)); g.setFillColor(rgb(c)); g.setLineWidth(w); g.move(to: CGPoint(x: r * 0.05, y: -r * 0.5)); g.addLine(to: CGPoint(x: r * 0.05, y: r * 0.7)); g.addQuadCurve(to: CGPoint(x: r * 0.6, y: r * 0.25), control: CGPoint(x: r * 0.55, y: r * 0.6)); g.strokePath(); let k = w * 0.4; g.fillEllipse(in: CGRect(x: -r * 0.6 - k * 0.5, y: -r * 0.8 - k * 0.5, width: r * 0.68 + k, height: r * 0.52 + k)) }
            case .bubble: g.setFillColor(rgb(colour, 0.22)); g.fillEllipse(in: CGRect(x: -r * 0.9, y: -r * 0.9, width: r * 1.8, height: r * 1.8)); g.setLineWidth(max(s * 0.08, 1)); g.strokeEllipse(in: CGRect(x: -r * 0.9, y: -r * 0.9, width: r * 1.8, height: r * 1.8)); g.setFillColor(rgb(0xFFFFFF, 0.9)); g.fillEllipse(in: CGRect(x: -r * 0.5, y: r * 0.2, width: r * 0.36, height: r * 0.36))
            case .square: g.fill(CGRect(x: -r, y: -r, width: s, height: s)); g.setFillColor(rgb(0xFFFFFF, 0.35)); g.fill(CGRect(x: -r, y: 0, width: r, height: r))
            case .glow: g.drawRadialGradient(CGGradient(colorsSpace: sRGB, colors: [rgb(mix(colour, 0xFFFFFF, 0.55), 1), rgb(colour, 0.75), rgb(colour, 0)] as CFArray, locations: [0, 0.35, 1])!, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: r, options: [])
            case .paw: g.fillEllipse(in: CGRect(x: -r * 0.52, y: -r * 0.75, width: r * 1.04, height: r * 0.86)); for (x, y) in [(-0.68, 0.1), (-0.25, 0.5), (0.25, 0.5), (0.68, 0.1)] as [(CGFloat, CGFloat)] { g.fillEllipse(in: CGRect(x: r * (x - 0.2), y: r * (y - 0.24), width: r * 0.4, height: r * 0.5)) }
            case .ring: g.setLineWidth(s * 0.06); g.strokeEllipse(in: CGRect(x: -r * 0.94, y: -r * 0.94, width: r * 1.88, height: r * 1.88))
            case .dot: g.fillEllipse(in: CGRect(x: -r, y: -r, width: s, height: s))
            case .snow:
                g.setLineWidth(max(s * 0.09, 1))
                for i in 0..<6 { g.saveGState(); g.rotate(by: CGFloat(i) * .pi / 3); g.move(to: .zero); g.addLine(to: CGPoint(x: 0, y: r * 0.92)); for x in [-0.28, 0.28] as [CGFloat] { g.move(to: CGPoint(x: 0, y: r * 0.5)); g.addLine(to: CGPoint(x: r * x, y: r * 0.78)) }; g.strokePath(); g.restoreGState() }
            case .puff: g.drawRadialGradient(CGGradient(colorsSpace: sRGB, colors: [rgb(colour, 0.55), rgb(colour, 0.32), rgb(colour, 0)] as CFArray, locations: [0, 0.5, 1])!, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: r, options: [])
            case .drop:
                let p = CGMutablePath(); p.move(to: CGPoint(x: 0, y: r)); p.addCurve(to: CGPoint(x: r * 0.62, y: -r * 0.36), control1: CGPoint(x: r * 0.12, y: r * 0.5), control2: CGPoint(x: r * 0.62, y: r * 0.1)); p.addArc(center: CGPoint(x: 0, y: -r * 0.36), radius: r * 0.62, startAngle: 0, endAngle: .pi, clockwise: true); p.addCurve(to: CGPoint(x: 0, y: r), control1: CGPoint(x: -r * 0.62, y: r * 0.1), control2: CGPoint(x: -r * 0.12, y: r * 0.5)); p.closeSubpath()
                g.addPath(p); g.fillPath(); g.setFillColor(rgb(0xFFFFFF, 0.6)); g.fillEllipse(in: CGRect(x: -r * 0.36, y: -r * 0.5, width: r * 0.22, height: r * 0.4))
            }
        }
    }
}
