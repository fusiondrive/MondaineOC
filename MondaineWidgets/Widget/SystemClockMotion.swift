import SwiftUI
import WidgetKit

// PRIVATE API — widget extension only, never the host app. Nothing here is linked: the modifier is looked up by
// name and decoded from its Codable form, so if Apple removes or renames it `driver` returns nil and the
// widget falls back to the public timeline clock.
//
// Verified on macOS 27.4 (26D5036l) desktop widgets:
//  - The archive keeps only period / timeZone / anchor / honorIdealizedDate. DatePublisher (fps),
//    ticksPerRotation and rotationPeriod are dropped, so they cannot be used in a widget.
//  - Angle = local seconds since a fixed date (2001-01-01 fits) / period, not since midnight: a period that
//    does not divide a day drifts from day to day. The renderer updates it about 20 times a second.
//  - Hands with a period of 60 s or less are hidden on the inactive desktop.
enum SystemClockMotion {
    /// nil when the private modifier is unavailable.
    static func driver(date: Date, timeZone: TimeZone) -> ClockHandDriver? {
        guard modifier(period: 3600, timeZone: timeZone) != nil else { return nil }
        return ClockHandDriver { hand, kind, side in
            switch kind {
            case .hour: return hand.systemRotation(period: 43_200, timeZone: timeZone)
            case .minute: return AnyView(SteppingMinuteHand(date: date, timeZone: timeZone, side: side, hand: hand))
            case .second: return AnyView(Stop2GoSecondHand(date: date, timeZone: timeZone, side: side, hand: hand))
            }
        }
    }

    fileprivate static func modifier(period: Double, timeZone: TimeZone) -> (any ViewModifier)? {
        struct Payload: Encodable {
            let period: Double, timeZone: TimeZone
            let anchor = [0.5, 0.5], honorIdealizedDate = false
        }
        guard let type = _typeByName("9WidgetKit24_ClockHandRotationEffectV") as? any Decodable.Type,
              let data = try? JSONEncoder().encode(Payload(period: period, timeZone: timeZone))
        else { return nil }
        return (try? JSONDecoder().decode(type, from: data)) as? any ViewModifier
    }
}

private extension View {
    func systemRotation(period: Double, timeZone: TimeZone) -> AnyView {
        // Rates add, so two nested hands of twice the period give the same angle while staying
        // above the 60 s limit under which the desktop hides a hand.
        if period <= 60 {
            return AnyView(systemRotation(period: period * 2, timeZone: timeZone)
                .systemRotation(period: period * 2, timeZone: timeZone))
        }
        guard let modifier = SystemClockMotion.modifier(period: period, timeZone: timeZone) else { return AnyView(self) }
        return apply(modifier)
    }
    private func apply<M: ViewModifier>(_ modifier: M) -> AnyView { AnyView(self.modifier(modifier)) }
}

/// 58.5 s sweep, 1.5 s hold at twelve, built only from constant-speed rotations.
/// The sweep needs a different phase each minute, so there is one hand per minute slot, and masks
/// that rotate with the clock choose which hand is visible. No timeline entry is needed at the hold.
private struct Stop2GoSecondHand: View {
    let date: Date, timeZone: TimeZone, side: CGFloat
    let hand: AnyView

    var body: some View {
        if Stop2Go.isAvailable(on: date, timeZone: timeZone) {
            ZStack {
                ZStack {
                    ForEach(Stop2Go.slots(at: date, timeZone: timeZone), id: \.slot) { slot, minute in
                        let day = Stop2Go.phaseDay(minute: minute, at: date, timeZone: timeZone)
                        hand.rotationEffect(.degrees(-Stop2Go.phase(minute: minute, day: day)))
                            .systemRotation(period: Stop2Go.sweep, timeZone: timeZone)
                            // Slots open and close inside the hold, while every sweeping hand is hidden.
                            .mask { gate(from: Double(slot) * 60 - 0.25, to: Double(slot) * 60 + 59, period: Double(Stop2Go.slotCount) * 60) }
                    }
                }
                .frame(width: side, height: side)
                .mask { gate(from: 0, to: Stop2Go.sweep, period: 60) }
                hand.mask { gate(from: Stop2Go.sweep, to: 60, period: 60) }
            }
            .frame(width: side, height: side)
        } else {
            hand.systemRotation(period: 60, timeZone: timeZone)
        }
    }

    private func gate(from: Double, to: Double, period: Double) -> some View {
        ClockGate(from: from, to: to, period: period, hub: 8, side: side, timeZone: timeZone)
    }
}

/// Minute hand that stands still and glides one mark, starting `Stop2Go.minuteLead` before the full minute,
/// when the second hand is released.
/// At rest each slot is a fixed hand. Slots of the same parity are exchanged by a slow gate while hidden, and the
/// parities swap in the middle of the glide, when all fixed hands are covered. The glide is one fast hand that is
/// uncovered only for that moment. Both sides use the same wheel, so exactly one of them is visible at any point.
private struct SteppingMinuteHand: View {
    let date: Date, timeZone: TimeZone, side: CGFloat
    let hand: AnyView

    var body: some View {
        if Stop2Go.isAvailable(on: date, timeZone: timeZone) {
            let count = Stop2Go.minuteSlotCount
            let slots = Stop2Go.slots(at: date, timeZone: timeZone, count: count)
            let start = -Stop2Go.minuteLead, end = start + Stop2Go.minuteGlide, middle = (start + end) / 2
            ZStack {
                ZStack {
                    ForEach(0..<2, id: \.self) { parity in
                        ZStack {
                            ForEach(slots.filter { $0.slot % 2 == parity }, id: \.slot) { slot, minute in
                                hand.rotationEffect(.degrees(Double(minute % 60) * 6))
                                    .mask {
                                        gate(from: Double(slot) * 60 - 30, to: Double(slot) * 60 + 90,
                                             period: Double(count) * 60, hub: 8)
                                    }
                            }
                        }
                        .frame(width: side, height: side)
                        .mask {
                            gate(from: Double(parity) * 60 + middle, to: Double(parity) * 60 + 60 + middle,
                                 period: 120, hub: 200)
                        }
                    }
                }
                .frame(width: side, height: side)
                .mask { gate(from: end, to: 60 + start, period: 60, hub: 200) }
                hand.rotationEffect(.degrees(-Stop2Go.minuteGlideOffset()))
                    .systemRotation(period: Stop2Go.minuteGlidePeriod, timeZone: timeZone)
                    .mask { gate(from: start, to: end, period: 60, hub: 200) }
            }
            .frame(width: side, height: side)
        } else {
            hand.systemRotation(period: 3_600, timeZone: timeZone)
        }
    }

    private func gate(from: Double, to: Double, period: Double, hub: CGFloat) -> some View {
        ClockGate(from: from, to: to, period: period, hub: hub, side: side, timeZone: timeZone)
    }
}

/// Covers the dial while seconds `from ..< to` of every `period` pass. It is a wedge of a wheel whose hub is
/// `hub` dial sides below the dial, so its edge crosses the dial almost upright; a farther hub crosses faster.
private struct ClockGate: View {
    let from: Double, to: Double, period: Double
    let hub: CGFloat, side: CGFloat
    let timeZone: TimeZone

    var body: some View {
        GateWedge(from: from, to: to, period: period)
            .frame(width: (hub + 1) * side * 2, height: (hub + 1) * side * 2)
            .systemRotation(period: period, timeZone: timeZone)
            .offset(y: hub * side)
            .frame(width: side, height: side)
    }
}

private struct GateWedge: Shape {
    let from: Double, to: Double, period: Double
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        path.move(to: center)
        path.addArc(center: center, radius: rect.width / 2, startAngle: .degrees(-90 - to / period * 360),
                    endAngle: .degrees(-90 - from / period * 360), clockwise: false)
        path.closeSubpath()
        return path
    }
}
