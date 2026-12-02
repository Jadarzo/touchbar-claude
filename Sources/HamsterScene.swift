import AppKit

/// Everything that changes from one frame to the next.
struct HamsterState {
    var wheelAngle: CGFloat = 0   // radians; decreases while running (clockwise)
    var legPhase: CGFloat = 0     // radians; drives the leg swing and body bob
    var load: CGFloat = 0         // smoothed CPU load, 0...1
    var asleep = true
    var time: CGFloat = 0         // seconds since launch; drives Zz, breathing, sweat
    var jump: CGFloat = 0         // 0...1 progress of a tap-jump, 0 when not jumping
}

/// Draws a hamster in a wheel into a 50 × 30 pt Control Strip slot.
/// The busier the CPU, the faster it runs; when the Mac is idle it curls up and sleeps.
enum HamsterScene {
    static let size = NSSize(width: 50, height: 30)

    private static let stand = NSColor(white: 0.32, alpha: 1)
    private static let rim = NSColor(white: 0.66, alpha: 1)
    private static let spoke = NSColor(white: 0.48, alpha: 1)
    private static let fur = NSColor(red: 0.96, green: 0.66, blue: 0.33, alpha: 1)
    private static let furDark = NSColor(red: 0.80, green: 0.50, blue: 0.24, alpha: 1)
    private static let belly = NSColor(red: 1.00, green: 0.92, blue: 0.80, alpha: 1)
    private static let pink = NSColor(red: 1.00, green: 0.55, blue: 0.62, alpha: 1)
    private static let sweat = NSColor(red: 0.45, green: 0.78, blue: 1.00, alpha: 1)

    static func draw(_ s: HamsterState, in bounds: NSRect) {
        let center = NSPoint(x: bounds.midX, y: bounds.midY + 0.5)
        let radius: CGFloat = 13.5
        let ground = center.y - (radius - 2)   // top of the inner rim's lowest point

        drawStand(center: center, bounds: bounds)
        drawWheel(center: center, radius: radius, angle: s.wheelAngle)

        if s.asleep && s.jump == 0 {
            drawSleeping(s, at: NSPoint(x: center.x, y: ground + 3.6))
        } else {
            let bob = abs(sin(s.legPhase)) * (0.5 + s.load)
            let hop = sin(.pi * s.jump) * 6
            drawRunning(s, at: NSPoint(x: center.x - 1, y: ground + 4.2 + bob + hop))
        }
    }

    // MARK: - Wheel

    private static func drawStand(center c: NSPoint, bounds: NSRect) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: c.x - 7, y: bounds.minY + 0.5))
        path.line(to: c)
        path.line(to: NSPoint(x: c.x + 7, y: bounds.minY + 0.5))
        path.lineWidth = 1.2
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        stand.setStroke()
        path.stroke()
    }

    private static func drawWheel(center c: NSPoint, radius r: CGFloat, angle: CGFloat) {
        let spokes = NSBezierPath()
        for k in 0..<8 {
            let a = angle + CGFloat(k) * .pi / 4
            spokes.move(to: NSPoint(x: c.x + cos(a) * 1.5, y: c.y + sin(a) * 1.5))
            spokes.line(to: NSPoint(x: c.x + cos(a) * (r - 2), y: c.y + sin(a) * (r - 2)))
        }
        spokes.lineWidth = 0.7
        spoke.withAlphaComponent(0.8).setStroke()
        spokes.stroke()

        let inner = NSBezierPath(ovalIn: NSRect(x: c.x - (r - 2), y: c.y - (r - 2), width: 2 * (r - 2), height: 2 * (r - 2)))
        inner.lineWidth = 0.6
        spoke.setStroke()
        inner.stroke()

        let outer = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        outer.lineWidth = 1.6
        rim.setStroke()
        outer.stroke()

        // Rungs between the rims make the rotation readable even at low speed.
        let rungs = NSBezierPath()
        for k in 0..<16 {
            let a = angle + CGFloat(k) * .pi / 8
            rungs.move(to: NSPoint(x: c.x + cos(a) * (r - 2), y: c.y + sin(a) * (r - 2)))
            rungs.line(to: NSPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r))
        }
        rungs.lineWidth = 0.6
        spoke.setStroke()
        rungs.stroke()

        rim.setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - 1.6, y: c.y - 1.6, width: 3.2, height: 3.2)).fill()
    }

    // MARK: - Hamster

    /// Runs `body` with the origin moved to `origin`, so the hamster is drawn in its own coordinates.
    private static func local(_ origin: NSPoint, scale: CGFloat = 0.9, _ body: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: origin.x, yBy: origin.y)
        t.scale(by: scale)
        t.concat()
        body()
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func oval(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)).fill()
    }

    private static func dot(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ color: NSColor) {
        oval(cx, cy, 2 * r, 2 * r, color)
    }

    private static func drawRunning(_ s: HamsterState, at origin: NSPoint) {
        local(origin) {
            // Speed lines once it's really going.
            let streak = min(1, max(0, (s.load - 0.45) * 2))
            if streak > 0 {
                let lines = NSBezierPath()
                for (y, len) in [(CGFloat(1.5), CGFloat(3.5)), (-1.5, 2.5)] {
                    lines.move(to: NSPoint(x: -14, y: y))
                    lines.line(to: NSPoint(x: -14 + len, y: y))
                }
                lines.lineWidth = 0.8
                lines.lineCapStyle = .round
                NSColor.white.withAlphaComponent(0.55 * streak).setStroke()
                lines.stroke()
            }

            let swing: CGFloat = 1.8
            dot(-7.6, 0.8, 1.3, furDark)                                        // tail
            oval(-4 + swing * sin(s.legPhase + .pi), -4.2, 3.4, 2.4, furDark)   // back leg
            oval(4 + swing * sin(s.legPhase), -4.2, 3.4, 2.4, furDark)          // front leg
            oval(0, 0, 15, 9, fur)                                              // body
            oval(1.5, -1.9, 9, 4.6, belly)                                      // belly
            dot(6.2, 1.6, 4.2, fur)                                             // head
            dot(7.4, 0.2, 2.0, belly)                                           // cheek
            dot(5.0, 5.4, 1.8, fur)                                             // ear
            dot(5.0, 5.4, 1.0, pink)
            dot(7.8, 2.5, 0.95, .black)                                         // eye
            dot(8.1, 2.8, 0.35, .white)
            dot(10.2, 1.3, 0.75, pink)                                          // nose

            // A drop of sweat when the CPU is pegged.
            if s.load > 0.75 {
                let fall = (s.time * 5).truncatingRemainder(dividingBy: 3)
                let y = 7.8 - fall
                sweat.withAlphaComponent(1 - fall / 3).setFill()
                let drop = NSBezierPath()
                drop.move(to: NSPoint(x: 9.8, y: y + 1.8))
                drop.curve(to: NSPoint(x: 9.8, y: y - 0.9),
                           controlPoint1: NSPoint(x: 8.6, y: y + 0.2),
                           controlPoint2: NSPoint(x: 8.8, y: y - 0.9))
                drop.curve(to: NSPoint(x: 9.8, y: y + 1.8),
                           controlPoint1: NSPoint(x: 10.8, y: y - 0.9),
                           controlPoint2: NSPoint(x: 11.0, y: y + 0.2))
                drop.fill()
            }
        }
    }

    private static func drawSleeping(_ s: HamsterState, at origin: NSPoint) {
        let breath = 1 + 0.05 * sin(s.time * 2.2)
        local(origin) {
            oval(0, 0, 14, 8 * breath, fur)                    // curled-up body
            oval(0.5, -2.2, 8, 3.2, belly)
            oval(2.6, -3.6, 2.6, 1.6, belly)                    // tucked paws
            oval(-1.2, -3.6, 2.6, 1.6, belly)
            dot(5.0, -0.3, 3.5, fur)                            // head
            dot(3.8, 2.8, 1.5, fur)                             // ear
            dot(3.8, 2.8, 0.8, pink)
            let eye = NSBezierPath()                            // closed eye
            eye.move(to: NSPoint(x: 5.5, y: 0.6))
            eye.curve(to: NSPoint(x: 7.3, y: 0.6),
                      controlPoint1: NSPoint(x: 6.0, y: -0.3),
                      controlPoint2: NSPoint(x: 6.8, y: -0.3))
            eye.lineWidth = 0.6
            NSColor.black.setStroke()
            eye.stroke()
            dot(8.3, -0.6, 0.65, pink)                          // nose
        }

        // Zz drifting up out of the wheel.
        for k in 0..<2 {
            let phase = (s.time * 0.6 + CGFloat(k) * 0.5).truncatingRemainder(dividingBy: 1)
            let size = 4.5 + phase * 3
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: size, weight: .heavy),
                .foregroundColor: NSColor.white.withAlphaComponent(0.85 * (1 - phase)),
            ]
            "z".draw(at: NSPoint(x: origin.x + 6 + phase * 4, y: origin.y + 4 + phase * 9), withAttributes: attrs)
        }
    }
}
