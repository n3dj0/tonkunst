import SwiftUI

struct QueueView: View {
    @Environment(MusicStore.self) private var store
    @Binding var showAccount: Bool
    @State private var editMode: EditMode = .inactive
    @State private var showPicker = false
    @State private var confirmClear = false

    private var isEmpty: Bool { store.currentTrack == nil && store.queue.upcoming.isEmpty }

    var body: some View {
        NavigationStack {
            Group {
                if store.isRestoringSession {
                    ProgressView("Opening Tonkunst…")
                } else if store.profile == nil {
                    WelcomeView(showAccount: $showAccount)
                } else if isEmpty {
                    ContentUnavailableView {
                        Label("Your Queue Is Empty", systemImage: "list.bullet")
                    } description: {
                        Text("Choose songs to play next or add them from your library.")
                    } actions: {
                        addSongsButton.buttonStyle(.borderedProminent)
                    }
                } else {
                    queueList
                }
            }
            .ambientScreen()
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !store.queue.history.isEmpty && !editMode.isEditing {
                        NavigationLink {
                            QueueHistoryView()
                        } label: {
                            Label("History", systemImage: "clock.arrow.circlepath")
                        }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !store.queue.upcoming.isEmpty {
                        if !editMode.isEditing { addSongsButton }
                        EditButton()
                    }
                }
            }
            .sheet(isPresented: $showPicker) { QueueSongPicker() }
            .onChange(of: store.queue.upcoming.isEmpty) { _, empty in
                if empty { editMode = .inactive }
            }
        }
        .environment(\.editMode, $editMode)
    }

    private var addSongsButton: some View {
        Button("Add Songs", systemImage: "plus") { showPicker = true }
            .disabled(store.queue.isFull)
    }

    private var queueList: some View {
        let upcoming = store.queue.upcoming
        return List {
            Section {
                if upcoming.isEmpty {
                    addSongsButton.ambientRows()
                } else {
                    ForEach(upcoming) { entry in
                        QueueSongRow(entry: entry) {
                            store.playFromQueue(entry.id)
                        }
                        .contextMenu {
                            if entry.id != upcoming.first?.id {
                                Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                                    store.queuePlayNext(entry.id)
                                }
                            }
                            Button("Remove from Queue", systemImage: "minus.circle", role: .destructive) {
                                store.removeUpcoming([entry.id])
                            }
                        }
                        .ambientRows()
                    }
                    .onMove { offsets, destination in
                        store.moveUpcoming(from: offsets, to: destination, in: upcoming)
                    }
                    .onDelete { offsets in
                        store.removeUpcoming(Set(offsets.map { upcoming[$0].id }))
                    }
                }
            } header: {
                HStack {
                    Text("Up Next")
                    if !upcoming.isEmpty {
                        Text("\(upcoming.count)").foregroundStyle(.secondary)
                        Spacer()
                        if store.currentTrack == nil && !editMode.isEditing {
                            Button("Play", systemImage: "play.fill") { store.next() }
                                .disabled(!upcoming.contains { store.canPlay($0.track) })
                        }
                        Button("Clear") { confirmClear = true }
                            .confirmationDialog("Clear Up Next?", isPresented: $confirmClear, titleVisibility: .visible) {
                                Button("Clear Up Next", role: .destructive) { store.clearUpcoming() }
                                Button("Cancel", role: .cancel) {}
                            }
                    }
                }
                .textCase(nil)
            }
        }
        .listStyle(.insetGrouped)
        .miniPlayerScrollClearance()
    }
}

private struct QueueSongRow: View {
    @Environment(MusicStore.self) private var store
    let entry: QueueEntry
    let play: () -> Void

    var body: some View {
        let track = entry.track
        Button(action: play) {
            TrackRowLabel(track: track, subtitle: track.artist, isOffline: store.offline.contains(track))
        }
        .buttonStyle(.plain)
        .disabled(!store.canPlay(track))
        .accessibilityHint("Play this song from the beginning")
    }
}

private struct QueueHistoryView: View {
    @Environment(MusicStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let history = store.queue.history
        List {
            ForEach(history) { entry in
                QueueSongRow(entry: entry) {
                    store.playFromQueue(entry.id)
                    dismiss()
                }
                .contextMenu { QueueActions(track: entry.track) }
                .ambientRows()
            }
            .onDelete { offsets in
                store.removeFromHistory(Set(offsets.map { history[$0].id }))
            }
        }
        .listStyle(.plain)
        .miniPlayerScrollClearance()
        .ambientScreen()
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if history.isEmpty {
                ContentUnavailableView("No Recently Played Songs", systemImage: "clock")
            }
        }
    }
}

private struct QueueSongPicker: View {
    @Environment(MusicStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    // Keep the order of taps, including selections made across different searches.
    @State private var selection: [MediaTrack] = []

    private var remaining: Int { PlaybackQueue.upcomingLimit - store.queue.upcoming.count }

    var body: some View {
        NavigationStack {
            SearchResultsView(query: query, isActive: true, showAllWhenEmpty: true) { track in
                let selected = selection.contains { $0.id == track.id }
                Button {
                    if selected { selection.removeAll { $0.id == track.id } }
                    else { selection.append(track) }
                } label: {
                    HStack {
                        TrackRowLabel(track: track, subtitle: track.artist, isOffline: store.offline.contains(track))
                        Image(systemName: selected ? "checkmark.circle.fill" : "plus.circle")
                            .font(.title2)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(.plain)
                .disabled(!selected && (selection.count >= remaining || !store.canPlay(track)))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            .ambientScreen()
            .navigationTitle("Add Songs")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Songs, artists, albums")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add (\(selection.count))") {
                        store.addToQueue(selection)
                        dismiss()
                    }
                    .disabled(selection.isEmpty || selection.count > remaining)
                }
            }
        }
    }
}
