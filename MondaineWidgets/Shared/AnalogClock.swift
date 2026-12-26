import SwiftUI
import WidgetKit

enum ClockHandKind { case hour, minute, second }

/// Turns a hand that points at twelve inside a `side`-square centred on the dial axis.
struct ClockHandDriver {
    let rotate: (_ hand: AnyView, _ kind: ClockHandKind, _ side: CGFloat) -> AnyView
    static func fixed(_ angles: ClockAngles) -> ClockHandDriver {
        ClockHandDriver { hand, kind, _ in
            let angle = switch kind { case .hour: angles.hour; case .minute: angles.minute; case .second: angles.second }
            return AnyView(hand.rotationEffect(.degrees(angle)))
        }
    }
}

/// Geometry ported from ClockView.m/layoutLayers (768pt reference canvas).
/// SwiftUI's downward Y axis reverses the AppKit pivot fractions and rotation sign.
struct AnalogClock: View {
    let date: Date
    let timeZone: TimeZone
    var showsSeconds = false
    var driver: ClockHandDriver?

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let scale = side / 768
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let dial = CGPoint(x: center.x - 0.25 * scale, y: center.y + scale)
            let driver = driver ?? .fixed(ClockAngles(date: date, timeZone: timeZone))
            ZStack(alignment: .topLeading) {
                Image("fs_face").resizable()
                    .frame(width: 734 * scale, height: 742 * scale).position(center)
                hand("fs_hour_shadow", width: 55, height: 327.5, pivot: 0.373,
                     kind: .hour, driver: driver, side: side, scale: scale, center: dial, drop: 4)
                hand("fs_hour", width: 32, height: 305, pivot: 0.373,
                     kind: .hour, driver: driver, side: side, scale: scale, center: dial)
                hand("fs_minute_shadow", width: 55, height: 448, pivot: 0.258,
                     kind: .minute, driver: driver, side: side, scale: scale, center: dial, drop: 4)
                hand("fs_minute", width: 32, height: 425, pivot: 0.258,
                     kind: .minute, driver: driver, side: side, scale: scale, center: dial)
                if showsSeconds {
                    // Entire seconds assembly rotates around the common dial center.
                    driver.rotate(AnyView(ZStack {
                        Image("fs_second_bar").resizable().frame(width: 12 * scale, height: 333 * scale)
                            .offset(y: (45.0 / 134.0 - 0.5) * 333 * scale)
                        Image("fs_second_end").resizable().frame(width: 60 * scale, height: 60 * scale)
                            .offset(y: -(1 - 45.0 / 134.0) * 333 * scale)
                    }
                    .frame(width: side, height: side)), .second, side).position(dial)
                }
                if showsSeconds {
                    Image("fs_second_center").resizable().frame(width: 28 * scale, height: 28 * scale).position(dial)
                    Image("fs_rivet").resizable().frame(width: 8 * scale, height: 12 * scale).position(dial)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(date, format: Date.FormatStyle(timeZone: timeZone).hour().minute()))
    }

    private func hand(_ asset: String, width: Double, height: Double, pivot: Double, kind: ClockHandKind,
                      driver: ClockHandDriver, side: CGFloat, scale: CGFloat, center: CGPoint, drop: Double = 0) -> some View {
        let hand = Image(asset).resizable()
            .frame(width: width * scale, height: height * scale)
            .offset(y: (pivot - 0.5) * height * scale)
            .frame(width: side, height: side)
        return driver.rotate(AnyView(hand), kind, side)
            .position(x: center.x, y: center.y + drop * scale)
    }
}

// MARK: - Vector dial

/// Vector Mondaine dial for WidgetKit's non-full-colour modes (macOS desktop "vibrant",
/// tinted/accented, clear glass), where the system discards bitmap colour and the
/// `fs_*` artwork would collapse into a grey slab. Ticks and hands are solid shapes so
/// the system can tint them; there is no dial plate, so the wallpaper/glass shows through.
/// Proportions are measured from the opaque bounds of fs_face / fs_hour / fs_minute and
/// expressed in units of the dial radius, so it lines up with `AnalogClock`.
struct VectorClock: View {
    let date: Date
    let timeZone: TimeZone
    var showsSeconds = false
    var driver: ClockHandDriver?

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let driver = driver ?? .fixed(ClockAngles(date: date, timeZone: timeZone))
            ZStack {
                DialTicks().fill(.primary)
                // One fill seen through the hands: translucent vibrant/tinted styles must not double up where
                // the hands cross, and system-turned hands are separate layers that a compositing group misses.
                Rectangle().fill(.primary)
                    .mask {
                        ZStack {
                            driver.rotate(hand(DialHand(tip: 0.52, tail: 0.31, width: 0.077), side), .hour, side)
                            driver.rotate(hand(DialHand(tip: 0.86, tail: 0.30, width: 0.077), side), .minute, side)
                            if showsSeconds { driver.rotate(hand(DialSecondHand(), side), .second, side) }
                        }
                    }
                    .widgetAccentable()
            }
            .frame(width: side, height: side)
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(date, format: Date.FormatStyle(timeZone: timeZone).hour().minute()))
    }

    private func hand(_ shape: some Shape, _ side: CGFloat) -> AnyView {
        AnyView(shape.frame(width: side, height: side))
    }
}

/// Dial radius inside a square frame: fs_face is 734pt on the 768pt reference canvas.
private func dialRadius(_ rect: CGRect) -> CGFloat { min(rect.width, rect.height) / 2 * (734.0 / 768.0) }

private struct DialTicks: Shape {
    func path(in rect: CGRect) -> Path {
        let r = dialRadius(rect)
        var path = Path()
        for i in 0..<60 {
            let major = i % 5 == 0
            let (inner, outer, width): (CGFloat, CGFloat, CGFloat) = major ? (0.747, 0.966, 0.077) : (0.865, 0.96, 0.019)
            let bar = CGRect(x: -width * r / 2, y: -outer * r, width: width * r, height: (outer - inner) * r)
            path.addPath(Path(bar), transform: CGAffineTransform(translationX: rect.midX, y: rect.midY)
                .rotated(by: Double(i) * .pi / 30))
        }
        return path
    }
}

/// Straight bar pointing at twelve; lengths in dial radii.
/// fs_hour and fs_minute are both untapered and the same width (0.077 R), so keep it that way.
private struct DialHand: Shape {
    let tip: CGFloat, tail: CGFloat, width: CGFloat
    func path(in rect: CGRect) -> Path {
        let r = dialRadius(rect)
        return Path(CGRect(x: rect.midX - width * r / 2, y: rect.midY - tip * r, width: width * r, height: (tip + tail) * r))
    }
}

/// Red railway hand (bar, disc, hub) with the proportions of the fs_second_* layout in `AnalogClock`.
private struct DialSecondHand: Shape {
    func path(in rect: CGRect) -> Path {
        let r = dialRadius(rect)
        func disc(_ radius: CGFloat, _ up: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: rect.midX - radius * r, y: rect.midY - (up + radius) * r, width: radius * r * 2, height: radius * r * 2))
        }
        return DialHand(tip: 0.603, tail: 0.305, width: 0.033).path(in: rect)
            .union(disc(0.082, 0.603)).union(disc(0.038, 0))
    }
}
