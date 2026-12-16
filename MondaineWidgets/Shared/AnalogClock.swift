import SwiftUI
import WidgetKit

/// Geometry ported from ClockView.m/layoutLayers (768pt reference canvas).
/// SwiftUI's downward Y axis reverses the AppKit pivot fractions and rotation sign.
struct AnalogClock: View {
    let date: Date
    let timeZone: TimeZone
    var showsSeconds = false

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let scale = side / 768
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let dial = CGPoint(x: center.x - 0.25 * scale, y: center.y + scale)
            let angles = ClockAngles(date: date, timeZone: timeZone)
            ZStack(alignment: .topLeading) {
                Image("fs_face").resizable()
                    .frame(width: 734 * scale, height: 742 * scale).position(center)
                hand("fs_hour_shadow", width: 55, height: 327.5, pivot: 0.373,
                     angle: angles.hour, scale: scale, center: dial, drop: 4)
                hand("fs_hour", width: 32, height: 305, pivot: 0.373,
                     angle: angles.hour, scale: scale, center: dial)
                hand("fs_minute_shadow", width: 55, height: 448, pivot: 0.258,
                     angle: angles.minute, scale: scale, center: dial, drop: 4)
                hand("fs_minute", width: 32, height: 425, pivot: 0.258,
                     angle: angles.minute, scale: scale, center: dial)
                if showsSeconds {
                    // Entire seconds assembly rotates around the common dial center.
                    ZStack {
                        Image("fs_second_bar").resizable().frame(width: 12 * scale, height: 333 * scale)
                            .offset(y: (45.0 / 134.0 - 0.5) * 333 * scale)
                        Image("fs_second_end").resizable().frame(width: 60 * scale, height: 60 * scale)
                            .offset(y: -(1 - 45.0 / 134.0) * 333 * scale)
                    }
                    .frame(width: side, height: side)
                    .rotationEffect(.degrees(angles.second)).position(dial)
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

    private func hand(_ asset: String, width: Double, height: Double, pivot: Double,
                      angle: Double, scale: CGFloat, center: CGPoint, drop: Double = 0) -> some View {
        let anchor = UnitPoint(x: 0.5, y: 1 - pivot)
        return Image(asset).resizable()
            .frame(width: width * scale, height: height * scale)
            .rotationEffect(.degrees(angle), anchor: anchor)
            .position(x: center.x, y: center.y + (pivot - 0.5) * height * scale + drop * scale)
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

    var body: some View {
        let angles = ClockAngles(date: date, timeZone: timeZone)
        ZStack {
            DialTicks().fill(.primary)
            ZStack {
                DialHand(angle: angles.hour, tip: 0.52, tail: 0.31, width: 0.077)
                DialHand(angle: angles.minute, tip: 0.86, tail: 0.30, width: 0.077)
            }
            .foregroundStyle(.primary)
            // One layer: translucent vibrant/tinted styles must not double up where the hands cross.
            .compositingGroup()
            .widgetAccentable()
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(date, format: Date.FormatStyle(timeZone: timeZone).hour().minute()))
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

/// Straight bar, `angle` in degrees clockwise from 12 o'clock; lengths in dial radii.
/// fs_hour and fs_minute are both untapered and the same width (0.077 R), so keep it that way.
private struct DialHand: Shape {
    let angle: Double
    let tip: CGFloat, tail: CGFloat, width: CGFloat
    func path(in rect: CGRect) -> Path {
        let r = dialRadius(rect)
        let path = Path(CGRect(x: -width * r / 2, y: -tip * r, width: width * r, height: (tip + tail) * r))
        return path.applying(CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: angle * .pi / 180))
    }
}
