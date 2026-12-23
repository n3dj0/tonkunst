import SwiftUI
import UIKit

struct LibraryView: View {
    @Environment(MusicStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab = 0
    @State private var isSearchPresented = false
    @State private var showPlayer = false
    @State private var showAccount = false
    @State private var displayedError: String?
    @State private var isShowingError = false

    private var tabSelection: Binding<Int> {
        Binding {
            selectedTab
        } set: { tab in
            // Activate search in the selection transaction, before its first
            // layout, so field presentation and focus happen together.
            isSearchPresented = tab == 4
            selectedTab = tab
        }
    }

    var body: some View {
        TabView(selection: tabSelection) {
            SongsView(showAccount: $showAccount).miniPlayerContainer(expanded: $showPlayer).tabItem { Label("Songs", systemImage: "music.note.list") }.tag(0)
            ArtistsView(showAccount: $showAccount).miniPlayerContainer(expanded: $showPlayer).tabItem { Label("Artists", systemImage: "person.2") }.tag(1)
            QueueView(showAccount: $showAccount).miniPlayerContainer(expanded: $showPlayer).tabItem { Label("Queue", systemImage: "list.bullet") }.tag(2)
            OfflineView(showAccount: $showAccount).miniPlayerContainer(expanded: $showPlayer).tabItem { Label("Offline", systemImage: "iphone.gen3") }.tag(3)
            SearchView(showAccount: $showAccount, isSearchPresented: $isSearchPresented, isActive: selectedTab == 4).miniPlayerContainer(expanded: $showPlayer).tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(4)
        }
        .connectionModeToast(isEnabled: !showAccount)
        .sheet(isPresented: $showPlayer) {
            NowPlayingView()
                .environment(store)
        }
        .sheet(isPresented: $showAccount) {
            AccountView()
                .environment(store)
                .presentationDetents([.height(560), .large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.recheckConnection() }
            if phase == .background {
                Task {
                    let token = UIApplication.shared.beginBackgroundTask(withName: String(localized: "Save Queue", bundle: AppLocalization.bundle))
                    await store.flushPersistence()
                    if token != .invalid { UIApplication.shared.endBackgroundTask(token) }
                }
            }
        }
        .onChange(of: store.errorMessage) { _, errorMessage in
            displayedError = errorMessage
            isShowingError = errorMessage != nil
        }
        .alert("Tonkunst", isPresented: $isShowingError) {
            Button("OK") {
                displayedError = nil
                store.errorMessage = nil
            }
        } message: {
            Text(displayedError ?? "")
        }
    }
}

private struct MiniPlayerClearanceKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private extension EnvironmentValues {
    var miniPlayerClearance: CGFloat {
        get { self[MiniPlayerClearanceKey.self] }
        set { self[MiniPlayerClearanceKey.self] = newValue }
    }
}

private struct MiniPlayerContainer: ViewModifier {
    @Environment(MusicStore.self) private var store
    @Binding var expanded: Bool
    @State private var playerHeight: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.miniPlayerClearance, store.currentTrack == nil ? 0 : playerHeight)
            .overlay(alignment: .bottom) {
                if store.currentTrack != nil {
                    MiniPlayer(expanded: $expanded)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { height in
                            playerHeight = height
                        }
                }
            }
    }
}

private struct MiniPlayerScrollClearance: ViewModifier {
    @Environment(\.miniPlayerClearance) private var clearance

    func body(content: Content) -> some View {
        // Extend the scrollable content without shrinking the list's viewport:
        // rows still pass behind the floating glass, and the last row clears it.
        content.contentMargins(.bottom, clearance, for: .scrollContent)
    }
}

extension View {
    fileprivate func miniPlayerContainer(expanded: Binding<Bool>) -> some View {
        modifier(MiniPlayerContainer(expanded: expanded))
    }

    func miniPlayerScrollClearance() -> some View {
        modifier(MiniPlayerScrollClearance())
    }
}

private extension View {
    /// Gives every tab the same breathing room below the fixed navigation header.
    func libraryHeaderSpacing() -> some View {
        safeAreaPadding(.top, 8)
    }

    /// The brand belongs to the top bar only while a collection is at rest.
    /// Once its content moves, the normal screen title keeps the navigation bar clear.
    func tonkunstBrandVisibility(_ isVisible: Binding<Bool>) -> some View {
        onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top < 8
        } action: { _, isAtTop in
            withAnimation(.easeOut(duration: 0.15)) {
                isVisible.wrappedValue = isAtTop
            }
        }
    }

    @ViewBuilder
    func pullToSearch(
        isRevealed: Bool,
        text: Binding<String>,
        prompt: String
    ) -> some View {
        if isRevealed {
            searchable(text: text, placement: .toolbar, prompt: Text(LocalizedStringKey(prompt)))
        } else {
            self
        }
    }

    /// SwiftUI can leave a searchable drawer open on a newly mounted list.
    /// Add it only after the user pulls past the list's top edge.
    func revealSearchOnPull(_ isRevealed: Binding<Bool>) -> some View {
        onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, offset in
            if offset < -20 {
                isRevealed.wrappedValue = true
            }
        }
    }
}

private struct TonkunstBrand: View {
    @AppStorage(AmbientStyle.storageKey) private var selection = AmbientStyle.standard.rawValue
    private var style: AmbientStyle { AmbientStyle(rawValue: selection) ?? .standard }

    var body: some View {
        Button { selection = style.next.rawValue } label: {
            Text("Tonkunst")
                .font(.system(size: 27, weight: .regular, design: .serif))
                .tracking(-0.8)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel("Tonkunst")
        .accessibilityValue("\(style.title) background")
        .accessibilityHint("Changes the background. Five backgrounds available.")
    }
}

struct ScreenHeader: View {
    let title: String
    var body: some View { HStack { Text(title).font(.largeTitle.weight(.bold)); Spacer(); ConnectionPill() }.padding(.horizontal).padding(.top, 10) }
}

struct SongsView: View {
    @Environment(MusicStore.self) private var store
    @Binding var showAccount: Bool
    @State private var filter = ""
    @State private var isBrandVisible = true
    @State private var isSearchRevealed = false
    private var songs: [MediaTrack] { filter.isEmpty ? store.tracks : store.tracks.filter { $0.matches(filter) } }

    var body: some View {
        NavigationStack {
            Group {
                if store.isRestoringSession {
                    ProgressView("Opening Tonkunst…")
                } else if store.profile == nil {
                    WelcomeView(showAccount: $showAccount)
                } else if store.isLoading && store.tracks.isEmpty {
                    ProgressView("Loading your music…")
                } else {
                    List(songs) { track in
                        SongRow(track: track).ambientRows()
                    }
                        .listStyle(.plain)
                        .miniPlayerScrollClearance()
                        .tonkunstBrandVisibility($isBrandVisible)
                        .refreshable { await store.refresh(isUserInitiated: true) }
                        .overlay {
                            if songs.isEmpty {
                                if filter.isEmpty {
                                    ContentUnavailableView(
                                        store.connectionAvailable ? String(localized: "No Songs Yet", bundle: AppLocalization.bundle) : String(localized: "No Downloaded Songs", bundle: AppLocalization.bundle),
                                        systemImage: "music.note",
                                        description: Text(store.connectionAvailable
                                            ? String(localized: "Your Jellyfin music library is empty.", bundle: AppLocalization.bundle)
                                            : String(localized: "Connect to Jellyfin and download songs to listen offline.", bundle: AppLocalization.bundle))
                                    )
                                } else {
                                    ContentUnavailableView.search(text: filter)
                                }
                            }
                        }
                        .revealSearchOnPull($isSearchRevealed)
                        .pullToSearch(isRevealed: isSearchRevealed, text: $filter, prompt: String(localized: "Songs, artists, albums", bundle: AppLocalization.bundle))
                }
            }
            .libraryHeaderSpacing()
            .ambientScreen()
            .navigationTitle(isBrandVisible ? "" : String(localized: "Songs", bundle: AppLocalization.bundle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isBrandVisible { TonkunstBrand() }
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ConnectionPill()
                    AccountButton(showAccount: $showAccount)
                }
            }
        }
    }
}

struct ArtistsView: View {
    @Environment(MusicStore.self) private var store
    @Binding var showAccount: Bool
    @State private var filter = ""
    @State private var isBrandVisible = true
    @State private var isSearchRevealed = false

    private var artists: [(name: String, tracks: [MediaTrack])] {
        Dictionary(grouping: store.tracks, by: \.artist)
            .map { ($0.key, $0.value) }
            .filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    ForEach(artists, id: \.name) { artist in
                        NavigationLink {
                            ArtistTracksView(artist: artist.name)
                        } label: {
                            HStack(spacing: MediaListLayout.spacing) {
                                Circle()
                                    .fill(Color.accentColor.gradient)
                                    .frame(width: MediaListLayout.artworkSize, height: MediaListLayout.artworkSize)
                                    .overlay {
                                        Text(String(artist.name.prefix(1)))
                                            .font(.title3.weight(.bold))
                                            .foregroundStyle(Color(uiColor: .systemBackground))
                                    }
                                MarqueeText(text: artist.name, isActive: store.currentTrack?.artist == artist.name)
                                Text("\(artist.tracks.count)")
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                            }
                            .mediaListRow()
                        }
                        .listRowInsets(MediaListLayout.insets)
                    }
                }
                .ambientRows()
            }
            .listStyle(.plain)
            .miniPlayerScrollClearance()
            .tonkunstBrandVisibility($isBrandVisible)
            .revealSearchOnPull($isSearchRevealed)
            .overlay {
                if artists.isEmpty {
                    if filter.isEmpty {
                        ContentUnavailableView(
                            "No Artists",
                            systemImage: "person.2",
                            description: Text("Artists from your music library will appear here.")
                        )
                    } else {
                        ContentUnavailableView.search(text: filter)
                    }
                }
            }
            .libraryHeaderSpacing()
            .ambientScreen()
            .navigationTitle(isBrandVisible ? "" : String(localized: "Artists", bundle: AppLocalization.bundle))
            .navigationBarTitleDisplayMode(.inline)
            .pullToSearch(isRevealed: isSearchRevealed, text: $filter, prompt: String(localized: "Search artists", bundle: AppLocalization.bundle))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isBrandVisible { TonkunstBrand() }
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ConnectionPill()
                    AccountButton(showAccount: $showAccount)
                }
            }
        }
    }
}

private struct ArtistTracksView: View {
    @Environment(MusicStore.self) private var store
    let artist: String
    @State private var filter = ""
    @State private var isSearchRevealed = false

    private var filteredTracks: [MediaTrack] {
        store.tracks.filter { $0.artist == artist && store.canPlay($0) && (filter.isEmpty || $0.matches(filter)) }
    }

    var body: some View {
        Group {
            if filteredTracks.isEmpty {
                ContentUnavailableView.search(text: filter)
            } else {
                List(filteredTracks) { track in
                    SongRow(track: track).ambientRows()
                }
                    .listStyle(.plain)
                    .miniPlayerScrollClearance()
                    .revealSearchOnPull($isSearchRevealed)
            }
        }
        .ambientScreen()
        .navigationTitle(artist)
        .navigationBarTitleDisplayMode(.inline)
        .pullToSearch(isRevealed: isSearchRevealed, text: $filter, prompt: String(localized: "Songs, albums", bundle: AppLocalization.bundle))
    }
}

struct OfflineView: View {
    @Environment(MusicStore.self) private var store
    @Binding var showAccount: Bool
    @State private var filter = ""
    @State private var isBrandVisible = true
    @State private var isSearchRevealed = false

    private var offlineTracks: [MediaTrack] {
        filter.isEmpty ? store.offlineTracks : store.offlineTracks.filter { $0.matches(filter) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.offlineTracks.isEmpty {
                    ContentUnavailableView(
                        "No Offline Music",
                        systemImage: "arrow.down.circle",
                        description: Text("Download songs from your library to listen without a connection.")
                    )
                } else if offlineTracks.isEmpty {
                    ContentUnavailableView.search(text: filter)
                } else {
                    List(offlineTracks) { track in
                        SongRow(track: track).ambientRows()
                    }
                        .listStyle(.plain)
                        .miniPlayerScrollClearance()
                        .tonkunstBrandVisibility($isBrandVisible)
                        .revealSearchOnPull($isSearchRevealed)
                }
            }
            .libraryHeaderSpacing()
            .ambientScreen()
            .navigationTitle(isBrandVisible ? "" : String(localized: "Offline", bundle: AppLocalization.bundle))
            .navigationBarTitleDisplayMode(.inline)
            .pullToSearch(isRevealed: isSearchRevealed, text: $filter, prompt: String(localized: "Songs, artists, albums", bundle: AppLocalization.bundle))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isBrandVisible { TonkunstBrand() }
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ConnectionPill()
                    AccountButton(showAccount: $showAccount)
                }
            }
        }
    }
}

struct SearchView: View {
    @Binding var showAccount: Bool
    @Binding var isSearchPresented: Bool
    let isActive: Bool
    @State private var query = ""

    var body: some View {
        NavigationStack {
            SearchResultsView(query: query, isActive: isActive) { track in
                SongRow(track: track)
            }
            .miniPlayerScrollClearance()
            .libraryHeaderSpacing()
            .ambientScreen()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, isPresented: $isSearchPresented,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: String(localized: "Search your collection", bundle: AppLocalization.bundle))
            .searchPresentationToolbarBehavior(.avoidHidingContent)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    TonkunstBrand()
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ConnectionPill()
                    AccountButton(showAccount: $showAccount)
                }
            }
        }
    }
}

struct SearchResultsView<Row: View>: View {
    @Environment(MusicStore.self) private var store
    let query: String
    let isActive: Bool
    var showAllWhenEmpty = false
    @ViewBuilder var row: (MediaTrack) -> Row
    @State private var results: [MediaTrack] = []
    @State private var completedRequest: Request?
    @State private var snapshot: (revision: MusicStore.LibraryRevision, tracks: [MediaTrack])?

    private struct Request: Equatable {
        let query: String
        let revision: MusicStore.LibraryRevision
        let isActive: Bool
    }

    private var request: Request {
        Request(query: query, revision: store.libraryRevision, isActive: isActive)
    }

    var body: some View {
        let request = request
        let hasCurrentResults = completedRequest == request
        // Keep the search host mounted when moving between empty, loading and
        // populated states, including during keyboard-driven layout changes.
        List(hasCurrentResults ? results : []) { track in
            row(track).ambientRows()
        }
        .listStyle(.plain)
        .overlay {
            if query.isEmpty && !showAllWhenEmpty {
                ContentUnavailableView(
                    "Search Your Music",
                    systemImage: "magnifyingglass",
                    description: Text("Find songs, artists and albums.")
                )
            } else if !hasCurrentResults {
                ProgressView().accessibilityLabel(Text("Search"))
            } else if results.isEmpty && query.isEmpty {
                ContentUnavailableView("No Songs Yet", systemImage: "music.note")
            } else if results.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .task(id: request) {
            guard request.isActive, showAllWhenEmpty || !request.query.isEmpty, !hasCurrentResults else { return }
            // Only obtain a new library snapshot when its content changes. In
            // offline mode, obtaining tracks also authorizes and sorts metadata.
            if snapshot?.revision != request.revision {
                snapshot = (request.revision, store.tracks)
            }
            guard let snapshot else { return }
            do {
                let matches = request.query.isEmpty ? snapshot.tracks
                    : try await LibrarySearch.results(for: request.query, in: snapshot.tracks)
                try Task.checkCancellation()
                results = matches
                completedRequest = request
            } catch {
                // A new query, library change or tab switch cancels obsolete work.
            }
        }
    }
}

private extension MediaTrack {
    func matches(_ query: String) -> Bool {
        title.localizedCaseInsensitiveContains(query) ||
        artist.localizedCaseInsensitiveContains(query) ||
        album.localizedCaseInsensitiveContains(query)
    }
}

struct AccountButton: View {
    @Environment(MusicStore.self) private var store
    @Binding var showAccount: Bool
    var body: some View {
        Button { showAccount = true } label: { ProfileAvatar(url: store.profile?.avatarURL) }
            .buttonStyle(.plain)
            .accessibilityLabel("Account and settings")
    }
}

struct WelcomeView: View {
    @Environment(MusicStore.self) private var store
    @Binding var showAccount: Bool

    var body: some View {
        VStack(spacing: 18) {
            Artwork(track: nil, size: 106)
            Text("Your music, beautifully yours.")
                .font(.title2.weight(.bold))
            Text("Connect Tonkunst to your Jellyfin server and take your collection anywhere.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 30)
            Button(store.savedProfiles.isEmpty ? String(localized: "Connect to Jellyfin", bundle: AppLocalization.bundle) : String(localized: "Choose Saved Account", bundle: AppLocalization.bundle)) {
                showAccount = true
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ProfileAvatar: View {
    let url: String?
    var body: some View {
        Group {
            if let url, let imageURL = URL(string: url) {
                AsyncImage(url: imageURL) { $0.resizable().scaledToFill() } placeholder: { fallback }
            } else {
                fallback
            }
        }
        .frame(width: 36, height: 36)
        .clipShape(Circle())
    }
    private var fallback: some View {
        Image(systemName: "person.fill")
            .font(.body.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.primary.opacity(0.12), in: Circle())
    }
}
