import SwiftUI

struct TodayView: View {
    @Environment(MoodStore.self) private var store
    /// 0 is today, 1 is yesterday, and so on.
    @State private var daysBack = 0

    private var day: Day { store.today.adding(days: -daysBack) }

    private var title: String {
        switch daysBack {
        case 0: return "Today"
        case 1: return "Yesterday"
        default: return day.date.formatted(.dateTime.weekday(.wide))
        }
    }

    var body: some View {
        let moods = store.moods(on: day)
        // The drop sits in the middle of the screen, with the date above it.
        ZStack(alignment: .top) {
            MoodRing(day: day, prompt: daysBack == 0 ? "How do you do?" : "How did you feel?")
                .padding(.horizontal, 8)
                .contentShape(Rectangle())
                .gesture(swipe)
                .frame(maxWidth: 480, maxHeight: .infinity)
                // Room for the date above and the note button below on short screens.
                .padding(.vertical, 80)
            PeriodStepper(
                title: title,
                subtitle: day.date.formatted(.dateTime.day().month(.wide).year()),
                canGoForward: daysBack > 0,
                step: move)
                .padding(.horizontal, 20)
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            NoteButton(day: day)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .padding(.bottom, 18)
        }
        .background { FluidBackground(moods: moods) }
        // After midnight, start again on the new day.
        .onChange(of: store.today) { daysBack = 0 }
    }

    private func move(_ amount: Int) { daysBack = max(0, daysBack - amount) }

    /// Swipe sideways to change day.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 30).onEnded { drag in
            guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
            withAnimation(.smooth) { move(drag.translation.width > 0 ? -1 : 1) }
        }
    }
}
