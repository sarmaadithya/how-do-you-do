import SwiftUI

typealias RGB = SIMD3<Double>

extension RGB {
    init(hex: UInt32) {
        self.init(Double((hex >> 16) & 0xFF) / 255,
                  Double((hex >> 8) & 0xFF) / 255,
                  Double(hex & 0xFF) / 255)
    }

    var color: Color { Color(.sRGB, red: x, green: y, blue: z) }

    func mixed(with other: RGB, by amount: Double) -> RGB { self + (other - self) * amount }
}

extension Mood {
    var rgb: RGB { RGB(hex: hex) }
    var color: Color { rgb.color }
}

extension [Mood] {
    /// One flat colour, or a blend when the day had several moods.
    var fill: AnyShapeStyle {
        switch count {
        case 0: AnyShapeStyle(Color.primary.opacity(0.08))
        case 1: AnyShapeStyle(self[0].color)
        default: AnyShapeStyle(LinearGradient(colors: map(\.color),
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }

    var names: String { map(\.name).formatted(.list(type: .and)) }
}

/// Colours for a 3 by 3 mesh that change slowly. A new colour enters from the side
/// where its mood sits, then spreads across.
struct ColorFlow {
    static let duration = 2.6
    /// How much later the far side starts than the near side.
    static let spread = 1.3

    private var from: [RGB]
    private var to: [RGB]
    private var start = Date.distantPast
    private var origin: Double?

    init(_ moods: [Mood]) {
        from = Self.mesh(for: moods)
        to = from
    }

    mutating func change(from old: [Mood], to new: [Mood], at now: Date = .now) {
        from = colors(at: now)
        to = Self.mesh(for: new)
        start = now
        let changed = Set(old).symmetricDifference(new)
        origin = changed.count == 1 ? changed.first?.angle : nil
    }

    func colors(at now: Date) -> [RGB] {
        let elapsed = now.timeIntervalSince(start)
        guard elapsed < Self.duration + Self.spread else { return to }
        return (0..<9).map { node in
            var delay = 0.0
            if let origin {
                // 0 next to the mood, 1 on the opposite side, 0.5 in the middle.
                let nearness = Self.angle(of: node).map { cos($0 - origin) } ?? 0
                delay = (1 - nearness) / 2 * Self.spread
            }
            let t = min(max((elapsed - delay) / Self.duration, 0), 1)
            return from[node].mixed(with: to[node], by: t * t * (3 - 2 * t))
        }
    }

    /// Rises from 0 to 1 and back while the colours change.
    func swell(at now: Date) -> Double {
        let t = now.timeIntervalSince(start) / Self.duration
        return t < 1 ? sin(t * .pi) : 0
    }

    private static func angle(of node: Int) -> Double? {
        node == 4 ? nil : atan2(Double(node / 3 - 1), Double(node % 3 - 1))
    }

    /// Each mood colours the part of the mesh closest to it.
    private static func mesh(for moods: [Mood]) -> [RGB] {
        if moods.isEmpty {
            let resting = [0xE4E1F5, 0xF6E6EE, 0xE2EEF4].map { RGB(hex: $0) }
            return (0..<9).map { resting[($0 + $0 / 3) % 3] }
        }
        return (0..<9).map { node in
            var sum = RGB.zero, total = 0.0
            for mood in moods {
                let weight = angle(of: node).map { exp(3 * cos($0 - mood.angle)) } ?? 1
                sum += mood.rgb * weight
                total += weight
            }
            return (sum / total).mixed(with: RGB(repeating: 1), by: node % 2 == 1 ? 0.2 : 0)
        }
    }
}

/// The gently moving mesh itself.
struct FluidMesh: View {
    let colors: [RGB]
    let time: Double

    var body: some View {
        MeshGradient(width: 3, height: 3, points: points, colors: colors.map(\.color))
    }

    private var points: [SIMD2<Float>] {
        func wave(_ speed: Double, _ offset: Double) -> Float {
            Float(sin(time * speed + offset) * 0.16)
        }
        return [
            [0, 0], [0.5 + wave(0.7, 0), 0], [1, 0],
            [0, 0.5 + wave(0.6, 1)],
            [0.5 + wave(0.9, 2), 0.5 + wave(0.8, 3)],
            [1, 0.5 + wave(0.5, 4)],
            [0, 1], [0.5 + wave(0.65, 5), 1], [1, 1],
        ]
    }
}

/// A circle whose edge ripples like a drop of liquid.
struct BlobShape: Shape {
    var time: Double
    var wobble: Double

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2 / (1 + wobble * 2.2)
        let steps = 120
        var path = Path()
        for step in 0..<steps {
            let angle = Double(step) / Double(steps) * 2 * .pi
            let ripple = sin(3 * angle + time) + 0.8 * sin(2 * angle - 1.3 * time)
                + 0.4 * sin(5 * angle + 0.7 * time)
            let r = radius * (1 + wobble * ripple)
            let point = CGPoint(x: rect.midX + r * cos(angle), y: rect.midY + r * sin(angle))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// The drop itself. Every frame is worked out from the clock, so SwiftUI's own
/// animations are switched off here; otherwise they hold the colours back.
struct LiquidDrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let moods: [Mood]
    @State private var flow: ColorFlow

    init(moods: [Mood]) {
        self.moods = moods
        _flow = State(initialValue: ColorFlow(moods))
    }

    var body: some View {
        TimelineView(.animation) { context in
            let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            let colors = flow.colors(at: context.date)
            let blob = BlobShape(time: time, wobble: 0.02)
            FluidMesh(colors: colors, time: time)
                .clipShape(blob)
                .overlay {
                    // Light catching the top of the drop.
                    blob.fill(RadialGradient(colors: [.white.opacity(0.6), .white.opacity(0)],
                                             center: UnitPoint(x: 0.32, y: 0.18),
                                             startRadius: 0, endRadius: 100))
                }
                .overlay {
                    blob.stroke(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.15),
                                                        .white.opacity(0.6)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 2)
                }
                .shadow(color: colors[4].color.opacity(0.55), radius: 22, y: 8)
                .scaleEffect(reduceMotion ? 1 : 1 + 0.035 * flow.swell(at: context.date))
        }
        .transaction { $0.animation = nil }
        .onChange(of: moods) { old, new in flow.change(from: old, to: new) }
    }
}

/// A still drop, for places that can't animate, such as widgets.
struct StillDrop: View {
    let moods: [Mood]

    var body: some View {
        let blob = BlobShape(time: 1.2, wobble: 0.02)
        FluidMesh(colors: ColorFlow(moods).colors(at: .now), time: 1.2)
            .clipShape(blob)
            .overlay {
                blob.fill(RadialGradient(colors: [.white.opacity(0.55), .white.opacity(0)],
                                         center: UnitPoint(x: 0.32, y: 0.18),
                                         startRadius: 0, endRadius: 60))
            }
            .overlay { blob.stroke(.white.opacity(0.6), lineWidth: 1.5) }
    }
}
