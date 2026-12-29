import SwiftUI

/// Six short animated steps, shown the first time the app opens.
struct IntroView: View {
    /// Raise this when the intro changes and everyone should see it again.
    static let version = 3

    let done: () -> Void
    @State private var page = 0

    private let pages = [
        (title: "Drag how you feel\ninto the drop", text: "Add as many moods as you like.\nThey blend together."),
        (title: "Changed your mind?", text: "Tap an empty spot\nto take that mood back out."),
        (title: "Add a note", text: "Tap the small note icon\nto write about your day."),
        (title: "See your colours", text: "After a month, the palette icon in Stats\nblends your days into one picture. The graph\nicon beside it shows your ups and downs."),
        (title: "Keep your moods safe", text: "Export to Excel in Stats, and import it\non a new iPhone. Want a monthly reminder?\nYou can switch it on there."),
        (title: "On your Home Screen\nand wrist", text: "Add a widget to log with one tap,\nor use the app on Apple Watch."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip", action: done)
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(.secondary)
                    .opacity(isLast ? 0 : 1)
                    .disabled(isLast)
            }
            .frame(height: 44)
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                Text(pages[page].title)
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .frame(height: 80)
                // The scene shrinks on short screens, so the words always fit.
                GeometryReader { proxy in
                    let scale = min(1, proxy.size.height / 398, proxy.size.width / 330)
                    scene
                        .frame(width: 330, height: 370)
                        .scaleEffect(scale)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .frame(maxHeight: 398)
                    .accessibilityHidden(true)
                Text(pages[page].text)
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 16)
            }
            .multilineTextAlignment(.center)
            .id(page)
            .transition(.blurReplace)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                ForEach(pages.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? Color.accentColor : Color.primary.opacity(0.18))
                        .frame(width: index == page ? 22 : 8, height: 8)
                }
            }
            .padding(.bottom, 20)
            .accessibilityHidden(true)
            Button {
                if isLast { done() } else { go(to: page + 1) }
            } label: {
                Text(isLast ? "Got it" : "Next")
                    .font(.system(.headline, design: .rounded))
                    .frame(maxWidth: 240, minHeight: 34)
            }
            .buttonStyle(.glassProminent)
            .padding(.bottom, 24)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30).onEnded { drag in
            guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
            go(to: page + (drag.translation.width < 0 ? 1 : -1))
        })
        .background { Rectangle().fill(.thickMaterial).ignoresSafeArea() }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityAddTraits(.isModal)
    }

    private var isLast: Bool { page == pages.count - 1 }

    private func go(to next: Int) {
        guard pages.indices.contains(next) else { return }
        withAnimation(.smooth(duration: 0.5)) { page = next }
    }

    @ViewBuilder private var scene: some View {
        switch page {
        case 0: RingDemo(takesOut: false)
        case 1: RingDemo(takesOut: true)
        case 2: NoteDemo()
        case 3: ColoursDemo()
        case 4: ExportDemo()
        default: DevicesDemo()
        }
    }
}

private func pause(_ seconds: Double) async {
    try? await Task.sleep(for: .seconds(seconds))
}

/// The demo finger. `at` is where its fingertip points.
private struct Hand: View {
    let at: CGSize
    let isDown: Bool
    let isVisible: Bool

    var body: some View {
        Image(systemName: "hand.point.up.left.fill")
            .font(.system(size: 38))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.5), radius: 5, y: 2)
            .scaleEffect(isDown ? 0.85 : 1, anchor: .topLeading)
            .opacity(isVisible ? 1 : 0)
            .offset(x: at.width + 20, y: at.height + 24)
    }
}

/// Steps 1 and 2: the real ring, played by the demo finger.
private struct RingDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let takesOut: Bool

    @State private var added: [Mood] = []
    @State private var held: Mood?
    @State private var isOver = false
    @State private var handAt = CGSize(width: 90, height: 190)
    @State private var isDown = false
    @State private var showsHand = false

    private static let demoMoods: [Mood] = [.happy, .calm, .tired]
    private let size = CGSize(width: 330, height: 359)

    init(takesOut: Bool) {
        self.takesOut = takesOut
        _added = State(initialValue: takesOut ? Self.demoMoods : [])
    }

    var body: some View {
        let layout = RingLayout(size: size)
        ZStack {
            MoodOrb(moods: added, prompt: "How do you do?")
                .frame(width: layout.drop, height: layout.drop)
                .scaleEffect(isOver ? 1.07 : 1)
            ForEach(added) { mood in
                EmptySpot(mood: mood) {}
                    .frame(width: layout.tile.width, height: layout.tile.height)
                    .offset(layout.home(of: mood))
                    .transition(.opacity)
            }
            ForEach(Mood.allCases) { mood in
                let isInside = added.contains(mood)
                MoodTile(mood: mood, isHeld: held == mood)
                    .frame(width: layout.tile.width, height: layout.tile.height)
                    .melted(isInside, isHeld: held == mood)
                    .offset(isInside || (isOver && held == mood) ? .zero : layout.home(of: mood))
                    .zIndex(held == mood ? 1 : 0)
            }
            Hand(at: handAt, isDown: isDown, isVisible: showsHand).zIndex(2)
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .task {
            if reduceMotion {
                added = takesOut ? [.happy, .tired] : Self.demoMoods
            } else if takesOut {
                await playTakingOut(layout)
            } else {
                await playAdding(layout)
            }
        }
    }

    private func playAdding(_ layout: RingLayout) async {
        await pause(0.8)
        while !Task.isCancelled {
            for mood in Self.demoMoods {
                withAnimation(.smooth(duration: 0.6)) { handAt = layout.home(of: mood); showsHand = true }
                await pause(0.7)
                withAnimation(.smooth(duration: 0.2)) { held = mood; isDown = true }
                await pause(0.3)
                withAnimation(.smooth(duration: 0.9)) { isOver = true; handAt = .zero }
                await pause(1)
                withAnimation(.smooth(duration: 0.8)) {
                    added.append(mood)
                    held = nil
                    isOver = false
                    isDown = false
                    showsHand = false
                }
                await pause(1.6)
            }
            await pause(2.6)
            withAnimation(.smooth(duration: 0.8)) { added = [] }
            await pause(1.6)
        }
    }

    private func playTakingOut(_ layout: RingLayout) async {
        await pause(1)
        while !Task.isCancelled {
            for mood in [Mood.calm, .tired] {
                withAnimation(.smooth(duration: 0.8)) { handAt = layout.home(of: mood); showsHand = true }
                await pause(1)
                withAnimation(.smooth(duration: 0.15)) { isDown = true }
                await pause(0.2)
                withAnimation(.smooth(duration: 0.8)) {
                    added.removeAll { $0 == mood }
                    isDown = false
                }
                await pause(0.8)
                withAnimation(.smooth(duration: 0.4)) { showsHand = false }
                await pause(1.8)
            }
            withAnimation(.smooth(duration: 0.8)) { added = Self.demoMoods }
            await pause(2)
        }
    }
}

/// Step 3: tap the icon, write a note.
private struct NoteDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    @State private var typed = 0
    @State private var isDown = false
    @State private var showsHand = false
    @State private var handAt = CGSize(width: 90, height: 170)

    private let note = "Long walk with an old friend."
    private let icon = CGSize(width: 0, height: 28)

    var body: some View {
        ZStack {
            MoodOrb(moods: [.happy, .calm], prompt: "")
                .frame(width: 168, height: 168)
                .offset(y: -92)
            NoteIcon(hasNote: typed > 0)
                .frame(width: 46, height: 46)
                .glassEffect(.regular, in: .circle)
                .scaleEffect(isDown ? 0.88 : 1)
                .offset(icon)
            if isOpen {
                // The full text holds the space, so the card doesn't grow while typing.
                ZStack(alignment: .topLeading) {
                    Text(note).hidden()
                    Text(String(note.prefix(typed)))
                }
                .font(.system(.body, design: .rounded))
                .padding(18)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))
                .offset(y: 112)
                .transition(.blurReplace.combined(with: .move(edge: .bottom)))
            }
            Hand(at: handAt, isDown: isDown, isVisible: showsHand)
        }
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            isOpen = true
            typed = note.count
            return
        }
        await pause(0.8)
        while !Task.isCancelled {
            withAnimation(.smooth(duration: 0.8)) { handAt = icon; showsHand = true }
            await pause(1)
            withAnimation(.smooth(duration: 0.15)) { isDown = true }
            await pause(0.2)
            withAnimation(.smooth(duration: 0.5)) { isDown = false; isOpen = true; showsHand = false }
            await pause(0.7)
            for count in 1...note.count {
                if Task.isCancelled { return }
                typed = count
                await pause(0.055)
            }
            await pause(2.6)
            withAnimation(.smooth(duration: 0.6)) { isOpen = false; typed = 0 }
            await pause(1.2)
        }
    }
}

/// Step 4: two different months as colour pictures.
private struct ColoursDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    private let months: [[(Mood, Double)]] = [
        [(.excited, 0.14), (.happy, 0.3), (.calm, 0.26), (.tired, 0.18), (.anxious, 0.12)],
        [(.happy, 0.14), (.calm, 0.12), (.meh, 0.14), (.tired, 0.24), (.anxious, 0.16), (.stressed, 0.2)],
        [(.excited, 0.34), (.happy, 0.3), (.calm, 0.2), (.sad, 0.16)],
    ]

    var body: some View {
        ZStack {
            ColourStack(stats: months[index].map { MoodStat(mood: $0.0, daysFelt: 1, share: $0.1) })
                .id(index)
                .transition(.opacity)
        }
        .frame(width: 176, height: 350)
        .clipShape(.rect(cornerRadius: 34))
        .overlay {
            RoundedRectangle(cornerRadius: 34).strokeBorder(.white.opacity(0.7), lineWidth: 3)
        }
        .shadow(color: .black.opacity(0.18), radius: 20, y: 10)
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                await pause(2.8)
                withAnimation(.smooth(duration: 1.4)) { index = (index + 1) % months.count }
            }
        }
    }
}

/// Step 5: tap export, pick a period, and carry the file to a new iPhone.
private struct ExportDemo: View {
    private enum Step { case waiting, choosing, moving, restored }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = Step.waiting
    @State private var scope = 0
    @State private var isDown = false
    @State private var showsHand = false
    @State private var isAcross = false
    @State private var handAt = CGSize(width: 90, height: 170)

    private let scopes = ["Month", "Year", "All"]
    private let rowCounts = [3, 5, 7]
    private let icon = CGSize(width: 0, height: -148)
    private let columns: [Mood] = [.excited, .happy, .calm, .tired]
    private let pattern = [[1, 1, 0, 0], [0, 1, 1, 0], [0, 0, 1, 1], [1, 0, 0, 0],
                           [0, 1, 0, 1], [0, 1, 1, 0], [1, 1, 0, 0]]

    var body: some View {
        ZStack {
            switch step {
            case .waiting, .choosing:
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 48, height: 48)
                    .glassEffect(.regular, in: .circle)
                    .scaleEffect(isDown ? 0.88 : 1)
                    .offset(icon)
                    .transition(.opacity)
                if step == .choosing {
                    VStack(spacing: 14) {
                        chips
                        sheet
                    }
                    .offset(y: 38)
                    .transition(.scale(scale: 0.25).combined(with: .opacity))
                }
            case .moving, .restored:
                HStack(spacing: 58) {
                    phone(isFull: true, label: "Old iPhone")
                    phone(isFull: step == .restored, label: "New iPhone")
                }
                .transition(.opacity)
                Image(systemName: "tablecells.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(Color.accentColor, in: .rect(cornerRadius: 15))
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 5)
                    .scaleEffect(step == .restored ? 0.3 : 1)
                    .opacity(step == .restored ? 0 : 1)
                    .offset(x: isAcross ? 94 : -94, y: -14)
                    .transition(.scale.combined(with: .opacity))
            }
            Hand(at: handAt, isDown: isDown, isVisible: showsHand)
        }
        .task { await play() }
    }

    private var chips: some View {
        HStack(spacing: 6) {
            ForEach(scopes.indices, id: \.self) { index in
                Text(scopes[index])
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(index == scope ? Color.white : Color.primary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(index == scope ? Color.accentColor : Color.primary.opacity(0.07),
                                in: .capsule)
            }
        }
    }

    private var sheet: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                cell(Color.primary.opacity(0.14)).frame(width: 66)
                ForEach(columns) { cell($0.color) }
            }
            ForEach(pattern.indices, id: \.self) { row in
                HStack(spacing: 4) {
                    cell(Color.primary.opacity(0.07)).frame(width: 66)
                    ForEach(columns.indices, id: \.self) { column in
                        cell(Color.primary.opacity(0.04))
                            .overlay {
                                Text(String(pattern[row][column]))
                                    .font(.system(.caption, design: .rounded, weight: .semibold))
                                    .foregroundStyle(pattern[row][column] == 1 ? .primary : .quaternary)
                            }
                    }
                }
                .opacity(row < rowCounts[scope] ? 1 : 0)
            }
        }
        .padding(12)
        .frame(width: 290)
        .background(Color(.systemBackground).opacity(0.75), in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
    }

    private func cell(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 5).fill(color).frame(height: 23)
    }

    private func phone(isFull: Bool, label: String) -> some View {
        VStack(spacing: 12) {
            ZStack {
                Color.primary.opacity(0.07)
                if isFull {
                    ColourStack(stats: ColoursView.example).transition(.opacity)
                }
            }
            .frame(width: 130, height: 264)
            .clipShape(.rect(cornerRadius: 28))
            .overlay {
                RoundedRectangle(cornerRadius: 28).strokeBorder(.primary.opacity(0.75), lineWidth: 4)
            }
            Text(label)
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private func play() async {
        if reduceMotion {
            isAcross = true
            step = .restored
            return
        }
        await pause(0.8)
        while !Task.isCancelled {
            withAnimation(.smooth(duration: 0.8)) { handAt = icon; showsHand = true }
            await pause(1)
            withAnimation(.smooth(duration: 0.15)) { isDown = true }
            await pause(0.2)
            scope = 0
            withAnimation(.smooth(duration: 0.6)) { isDown = false; step = .choosing; showsHand = false }
            await pause(1.2)
            for next in 1..<scopes.count {
                withAnimation(.smooth(duration: 0.5)) { scope = next }
                await pause(1.1)
            }
            await pause(0.4)
            withAnimation(.smooth(duration: 0.8)) { step = .moving }
            await pause(1.3)
            withAnimation(.smooth(duration: 1.2)) { isAcross = true }
            await pause(1.3)
            withAnimation(.smooth(duration: 1.4)) { step = .restored }
            await pause(3.4)
            withAnimation(.smooth(duration: 0.6)) { step = .waiting }
            await pause(0.7)
            isAcross = false
            await pause(0.5)
        }
    }
}

/// Step 6: one tap on the widget, and the watch shows it too.
private struct DevicesDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var added: [Mood] = []
    @State private var isDown = false
    @State private var showsHand = false
    @State private var handAt = CGSize(width: 90, height: 170)

    var body: some View {
        ZStack {
            widget.offset(y: -100)
            watch.offset(y: 88)
            Hand(at: handAt, isDown: isDown, isVisible: showsHand)
        }
        .task { await play() }
    }

    private var widget: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Day.today.date, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
            widgetContent
        }
        .padding(16)
        .background(Color(.systemBackground).opacity(0.8), in: .rect(cornerRadius: 28))
        .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
    }

    private var widgetContent: some View {
        HStack(spacing: 14) {
            LiquidDrop(moods: added)
                .frame(width: 112, height: 112)
                .overlay {
                    Text(added.isEmpty ? "How do\nyou do?" : added.names)
                        .font(.system(.footnote, design: .rounded, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.black.opacity(0.8))
                        .padding(16)
                        .id(added)
                        .transition(.blurReplace)
                }
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(0..<4, id: \.self) { row in
                    GridRow {
                        tile(Mood.allCases[row * 2])
                        tile(Mood.allCases[row * 2 + 1])
                    }
                }
            }
            .frame(width: 148, height: 112)
        }
    }

    private func tile(_ mood: Mood) -> some View {
        let isInside = added.contains(mood)
        return ZStack {
            if isInside {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(mood.color, style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            } else {
                RoundedRectangle(cornerRadius: 9).fill(mood.color.opacity(0.85))
            }
            Text(mood.name)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isInside ? AnyShapeStyle(.secondary) : AnyShapeStyle(.black.opacity(0.8)))
                .padding(.horizontal, 3)
        }
        .scaleEffect(isDown && mood == next ? 0.92 : 1)
    }

    private var watch: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.16))
                .frame(width: 84, height: 206)
            RoundedRectangle(cornerRadius: 40)
                .fill(.black)
                .frame(width: 136, height: 158)
                .overlay {
                    RoundedRectangle(cornerRadius: 40).strokeBorder(.gray.opacity(0.7), lineWidth: 4)
                }
            Capsule().fill(.gray).frame(width: 7, height: 26).offset(x: 71, y: -22)
            LiquidDrop(moods: added).frame(width: 66, height: 66)
            ForEach(Mood.allCases) { mood in
                Circle()
                    .fill(mood.color.opacity(added.contains(mood) ? 0.2 : 1))
                    .frame(width: 11, height: 11)
                    .offset(x: cos(mood.angle) * 49, y: sin(mood.angle) * 58)
            }
        }
    }

    private var next: Mood { added.isEmpty ? .happy : .calm }

    /// The middle of a tile, measured from the centre of the scene.
    private func place(of mood: Mood) -> CGSize {
        mood == .happy ? CGSize(width: 102, height: -132) : CGSize(width: 25, height: -103)
    }

    private func play() async {
        if reduceMotion {
            added = [.happy, .calm]
            return
        }
        await pause(0.9)
        while !Task.isCancelled {
            for mood in [Mood.happy, .calm] {
                withAnimation(.smooth(duration: 0.8)) { handAt = place(of: mood); showsHand = true }
                await pause(1)
                withAnimation(.smooth(duration: 0.15)) { isDown = true }
                await pause(0.2)
                withAnimation(.smooth(duration: 0.6)) { isDown = false; added.append(mood) }
                await pause(0.6)
                withAnimation(.smooth(duration: 0.4)) { showsHand = false }
                await pause(2.8)
            }
            withAnimation(.smooth(duration: 0.8)) { added = [] }
            await pause(1.8)
        }
    }
}
