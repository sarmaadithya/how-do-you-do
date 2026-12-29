import SwiftUI

/// The big drop with the eight moods around it. Drag a mood into the drop to add it.
/// Tap the empty spot it left behind to take it back out.
struct MoodRing: View {
    @Environment(MoodStore.self) private var store
    let day: Day
    let prompt: String
    /// Told when a tile is picked up and let go.
    var onHold: (Bool) -> Void = { _ in }

    private struct Held: Equatable {
        let mood: Mood
        let translation: CGSize
    }

    /// The tile under the finger. Resets by itself, also when iOS interrupts the drag.
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.5, bounce: 0.35)))
    private var held: Held?
    @State private var nudged: Mood?

    var body: some View {
        let chosen = store.moods(on: day)
        VStack(spacing: 12) {
            GeometryReader { proxy in
                let layout = RingLayout(size: proxy.size)
                let isOver = held.map { layout.isOverDrop($0.mood, moved: $0.translation) } ?? false
                ZStack {
                    MoodOrb(moods: chosen, prompt: prompt)
                        .frame(width: layout.drop, height: layout.drop)
                        .scaleEffect(isOver ? 1.07 : 1)
                        .animation(.spring(duration: 0.4, bounce: 0.4), value: isOver)

                    ForEach(chosen) { mood in
                        EmptySpot(mood: mood) { toggle(mood) }
                            .frame(width: layout.tile.width, height: layout.tile.height)
                            .offset(layout.home(of: mood))
                            .transition(.opacity)
                    }

                    ForEach(Mood.allCases) { mood in
                        tile(mood, isInside: chosen.contains(mood), layout: layout)
                            .zIndex(held?.mood == mood ? 1 : 0)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .sensoryFeedback(.impact(flexibility: .soft), trigger: isOver) { _, over in over }
            }
            .aspectRatio(0.92, contentMode: .fit)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: chosen)
            .onChange(of: held != nil) { _, isHolding in onHold(isHolding) }

            if store.saveFailed {
                Label("Couldn't save. Check that your iPhone has free storage.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private func tile(_ mood: Mood, isInside: Bool, layout: RingLayout) -> some View {
        let isHeld = held?.mood == mood
        let home = layout.home(of: mood)
        // Inside the drop, a tile rests at the centre, tiny and invisible. Moving between
        // the two states is what makes it melt in and float back out.
        var offset = isInside ? .zero : home
        if isHeld, !isInside, let moved = held?.translation {
            offset.width += moved.width
            offset.height += moved.height
        } else if nudged == mood, !isInside {
            offset = CGSize(width: home.width * 0.86, height: home.height * 0.86)
        }
        return MoodTile(mood: mood, isHeld: isHeld)
            .frame(width: layout.tile.width, height: layout.tile.height)
            .melted(isInside, isHeld: isHeld)
            .offset(offset)
            .animation(.spring(duration: 0.25), value: isHeld)
            .allowsHitTesting(!isInside)
            .onTapGesture { nudge(mood) }
            .gesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .global)
                    .updating($held) { drag, held, _ in
                        held = Held(mood: mood, translation: drag.translation)
                    }
                    .onEnded { drag in
                        if layout.isOverDrop(mood, moved: drag.translation) { toggle(mood) }
                    })
            .accessibilityElement()
            .accessibilityLabel(mood.name)
            .accessibilityHint("Adds this mood to the day")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { toggle(mood) }
            .accessibilityHidden(isInside)
    }

    private func toggle(_ mood: Mood) {
        withAnimation(.smooth(duration: 0.8)) { store.toggle(mood, on: day) }
    }

    /// A tap doesn't add the mood. The tile leans towards the drop to show where it goes.
    private func nudge(_ mood: Mood) {
        withAnimation(.smooth(duration: 0.2)) {
            nudged = mood
        } completion: {
            withAnimation(.spring(duration: 0.5, bounce: 0.5)) { nudged = nil }
        }
    }
}

/// Where everything in the ring sits, measured from its centre.
struct RingLayout {
    let tile: CGSize
    let reach: CGSize
    let drop: CGFloat

    init(size: CGSize) {
        tile = CGSize(width: size.width * 0.22, height: size.height * 0.145)
        reach = CGSize(width: (size.width - tile.width) / 2, height: (size.height - tile.height) / 2)
        drop = max(0, (reach.width - tile.width / 2 - 5) * 2)
    }

    func home(of mood: Mood) -> CGSize {
        CGSize(width: cos(mood.angle) * reach.width, height: sin(mood.angle) * reach.height)
    }

    /// True once the middle of the tile has crossed the edge of the drop.
    func isOverDrop(_ mood: Mood, moved: CGSize) -> Bool {
        let home = home(of: mood)
        return hypot(home.width + moved.width, home.height + moved.height) < drop / 2
    }
}

/// One rounded glass rectangle in the ring.
struct MoodTile: View {
    let mood: Mood
    var isHeld = false

    var body: some View {
        Text(mood.name)
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(isHeld ? Color.black.opacity(0.85) : Color.primary)
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: 20))
            .glassEffect(.regular.tint(mood.color.opacity(isHeld ? 0.9 : 0.5)).interactive(),
                         in: .rect(cornerRadius: 20))
    }
}

/// The faint outline left in the ring while a mood is in the drop.
struct EmptySpot: View {
    let mood: Mood
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(mood.name)
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    RoundedRectangle(cornerRadius: 20)
                        .strokeBorder(mood.color.opacity(0.8),
                                      style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mood.name), added")
        .accessibilityHint("Takes this mood back out")
    }
}

/// "‹ December 2026 ›"
struct PeriodStepper: View {
    let title: String
    var subtitle: String?
    let canGoForward: Bool
    let step: (Int) -> Void

    var body: some View {
        HStack {
            button("chevron.left", "Earlier", by: -1)
            Spacer()
            VStack(spacing: 2) {
                Text(title)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .contentTransition(.numericText())
            Spacer()
            button("chevron.right", "Later", by: 1)
                .disabled(!canGoForward)
        }
    }

    private func button(_ icon: String, _ label: String, by amount: Int) -> some View {
        Button {
            withAnimation(.smooth) { step(amount) }
        } label: {
            Image(systemName: icon)
                .font(.headline)
                .frame(width: 32, height: 32)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
    }
}

/// Colour key for the calendars.
struct MoodLegend: View {
    private let columns = [GridItem(.adaptive(minimum: 94), alignment: .leading)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
            ForEach(Mood.allCases) { mood in
                HStack(spacing: 7) {
                    Circle().fill(mood.color).frame(width: 14, height: 14)
                    Text(mood.name).font(.subheadline).fixedSize()
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

extension View {
    /// How a tile looks once it has dissolved into the drop, or while it is held.
    func melted(_ isInside: Bool, isHeld: Bool) -> some View {
        scaleEffect(isInside ? 0.2 : isHeld ? 1.1 : 1)
            .blur(radius: isInside ? 10 : 0)
            .opacity(isInside ? 0 : 1)
    }

    /// A rounded sheet of glass.
    func glassCard(cornerRadius: CGFloat = 28, padding: CGFloat = 18) -> some View {
        self.padding(padding)
            .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }
}
