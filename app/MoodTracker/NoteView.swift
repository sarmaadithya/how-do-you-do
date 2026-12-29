import SwiftUI

/// A small icon that opens the day's note. It fills in once there is one.
struct NoteButton: View {
    @Environment(MoodStore.self) private var store
    let day: Day
    @State private var isOpen = false

    var body: some View {
        let hasNote = !store.note(on: day).isEmpty
        Button { isOpen = true } label: { NoteIcon(hasNote: hasNote) }
            .accessibilityLabel(hasNote ? "Edit note" : "Add a note")
            .sheet(isPresented: $isOpen) { NoteEditor(day: day) }
    }
}

struct NoteIcon: View {
    let hasNote: Bool

    var body: some View {
        Image(systemName: hasNote ? "note.text" : "note.text.badge.plus")
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(hasNote ? Color.accentColor : Color.secondary)
            .contentTransition(.symbolEffect(.replace))
    }
}

private struct NoteEditor: View {
    @Environment(MoodStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let day: Day
    @State private var text = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .font(.system(.body, design: .rounded))
                .scrollContentBackground(.hidden)
                .focused($isTyping)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("What made your day?")
                            .font(.system(.body, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
                .padding(.horizontal, 20)
                .navigationTitle(Text(day.date, format: .dateTime.weekday(.wide).day().month(.wide)))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", systemImage: "checkmark") { dismiss() }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            text = store.note(on: day)
            isTyping = true
        }
        // Saved while typing, so nothing is lost if the sheet is swiped away.
        .onChange(of: text) { store.setNote(text, on: day) }
    }
}
