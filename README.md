# Tonkunst

Tonkunst is a native SwiftUI iPhone/iPad music client for a Jellyfin collection.

## Screenshots

Tonkunst on an iPhone Air simulator with a sample music library. Select a screenshot to view it at full size.

| Songs | Queue | Now Playing |
| :---: | :---: | :---: |
| [<img src="docs/screenshots/songs.webp" width="245" alt="Album covers and track durations in the Songs tab, with the mini-player above the tab bar">](docs/screenshots/songs.webp) | [<img src="docs/screenshots/queue.webp" width="245" alt="Afterglow marked Now Playing, with upcoming tracks above and shaded playback history below">](docs/screenshots/queue.webp) | [<img src="docs/screenshots/now-playing.webp" width="245" alt="Dark-mode player sheet showing the Low Sun album cover, seek slider, and playback controls">](docs/screenshots/now-playing.webp) |

## Included

- LAN Jellyfin sign-in (including `http://` servers), with successful server connections and access tokens stored in the iOS Keychain
- Saved account selection after sign-out, with support for adding or forgetting accounts
- Songs, Artists, Queue, Offline, and Search tabs
- Connection status that changes from Jellyfin-connected to offline-only
- Native `AVPlayer` playback, lock-screen controls, background audio, transport controls, shuffle, repeat, seek, and AirPlay
- Jellyfin universal AAC/M4A playback URLs so files such as MP3, AAC, FLAC, M4A, and Opus can be served in an iOS-compatible form
- Download/remove music for offline playback, stored in Files under **On My iPhone → Tonkunst → Accounts → Account name (server) → Artist → Album → Song**, with an `iphone.gen3` availability indicator. Each server/account has its own files and download index. Folder and song names use readable labels; duplicate names get numbered suffixes instead of IDs.
- Light and dark mode through SwiftUI’s system materials and semantic colors

## Run

1. Open `Tonkunst.xcodeproj` in Xcode 26 or later (Swift 6.2+).
2. Choose an iOS 26+ simulator or a signed physical iPhone/iPad and run.
3. Open the account avatar and enter the LAN host of your Jellyfin server, for example `192.168.1.25`, select HTTP and port `8096`, then enter your Jellyfin account credentials.

At launch, Tonkunst shows its opening interface while the saved account and offline files restore in the background. Downloaded songs are available while the server refresh completes. Lock-screen media controls initialize when playback first starts. To check cold-start behavior, terminate the app and launch it from the Home Screen without the debugger, both with and without network access and with a populated offline library.

After a successful sign-in, Tonkunst keeps the server address and Jellyfin access token in the Keychain. Sign Out ends the active session while leaving that saved account available to reconnect without entering the server or password again. The account screen also lets you add another account or swipe a saved account to forget it.

The app permits local HTTP because many home Jellyfin servers do not have TLS configured. For distribution, prefer HTTPS whenever your Jellyfin setup supports it.

Manual library refreshes have a 10-second cooldown after each attempt, including failures. The account screen shows a countdown until refreshing is available again. Pull to refresh shares the same limit, and overlapping library requests are ignored. Automatic connection refreshes can run during the manual cooldown.

You can copy downloaded audio from Files. Keep the files in their Tonkunst folders if you want the app to continue playing them offline.

Existing downloads migrate automatically when their saved metadata identifies their Jellyfin server and user. Migration copies audio before saving the new index, then removes the old copy after that save succeeds. Downloads whose account cannot be established remain in Files and are counted in Account & Settings; they are not assigned to the current account. Signing out hides that account's downloads in the app and preserves its files for the next sign-in. Download indexes use relative paths so iOS sandbox changes do not invalidate them.

Existing ID-based account folders and song filenames upgrade to readable names on launch, including downloads belonging to other saved accounts. Account names include the server hostname, for example **Listener (music.example)**. Names remain stable after account or song metadata changes. Accounts with identical labels get separate numbered folders, and existing files are preserved if their names conflict. Migration keeps the original audio until the updated index is saved and can retry after a storage failure.

Queue and offline-file persistence run in serial actors away from the UI thread. Queue saves are ordered and flushed when the app enters the background. A corrupt Queue archive is preserved as a backup and a fresh Queue can be saved. Filesystem and manifest errors are surfaced instead of reporting a successful download or deletion.

## Queue and playback

Long-press a song in any song list and choose **Add to Queue**. The Queue holds up to 1,000 upcoming occurrences and the latest 100 played occurrences. Duplicate songs are supported. Tap a song in the library to play it immediately while retaining upcoming songs. Use the **Play** icon in the Queue toolbar, to the left of the connection and account controls, to start or resume the Queue.

The Queue opens centered on the bold current song. Upcoming songs are above it, with the next song closest to the current song. Shaded played songs are below, newest first. Tap any playable Queue song to play it from the beginning. Replaying a played song moves that occurrence out of history into the centered current position and places the previous current song at the top of history, retaining upcoming songs. Long-press for **Play Next**, **Delete from Queue**, **Move Up**, or **Move Down**. Movement follows the visual direction within upcoming or played songs; the current song remains the boundary. Play Next on a played/current song adds a new occurrence. Deleting the current song advances playback. The Queue is saved on this device after each change and restored after app relaunch, including history, the current song, and upcoming songs. Playback stays paused and resumes the current song from its beginning. Each account has its own saved Queue; switching accounts or signing out does not delete it. It does not sync to Jellyfin.

Shuffle randomizes upcoming songs when enabled; turning it off retains that visible order. Previous returns to a played song (or restarts after four seconds), placing the current song back in upcoming; at the upcoming limit it restarts instead. Repeat cycles Off → All songs → One song. All replays retained history and the current song after upcoming songs finish. One repeats on completion; Next still advances. Unavailable songs remain queued and are skipped until playable.

Run `Tests/run-playback-tests.sh` for Queue limits, duplicates, history, ordering, repeat, and removal regression tests.

The Search tab presents and focuses its native search field with tab selection. Its list stays mounted while results change. Searches run on the concurrent executor, cancel when the query or library changes, and reuse results when reopening an unchanged search. Empty searches do not scan the library. To check presentation latency, open Search after a fresh install and again after switching tabs, with and without an existing query; check keyboard readiness and immediate typing on a physical device launched from the Home Screen as well as under the debugger.

Run `swift test` on macOS 15+ with Swift 6.2+ for the Swift Testing suite covering account isolation and switching, credential-safe and retryable migration, sandbox path changes, corrupt Queue recovery, filesystem failures, API errors/cancellation, playback commands and interruptions, offline observation, and German localization/plurals. Playback tests use injected drivers and audio-session clients. `Package.swift` builds these core services for tests; the iOS app remains in the Xcode project and uses Swift 6 language mode with complete concurrency checking. See [CODE_REVIEW.md](CODE_REVIEW.md) for the implementation status and device validation still needed.

Now Playing opens as a compact sheet fitted to its artwork, metadata, and controls, with a reachable drag indicator. Pull down to return to the mini-player, or tap Done. It scrolls when its content exceeds the available height on small screens or with large text. Dragging its position slider previews the time and submits one seek when released; VoiceOver can adjust it in five-second steps. Playback pauses when headphones disconnect and follows the system's interruption/resume permission without overriding a manual pause. Interface and error resources are provided in English and German.

The app declares its app-only UserDefaults use in `PrivacyInfo.xcprivacy`, retains the local-network ATS exception for LAN servers, and uses a random installation identifier for Jellyfin's client identifier. It does not read the device's vendor identifier or include advertising/tracking SDKs.

## Ambient backgrounds

Tap the **Tonkunst** wordmark in any tab's header to cycle through Standard → Aurora → Dusk → Lagoon → Ember → Standard. The selection is saved on the device and shared across tabs, detail screens, and sheets. Standard retains the system light/dark background; each gradient adapts to the current appearance and drifts over a two-minute cycle.

The wordmark remains visually unchanged and is a labeled, 44-point-high button for VoiceOver and other assistive controls. Reduce Motion freezes the gradient. Reduce Transparency freezes and further mutes it; Increase Contrast strengthens the neutral background overlay. Animation pauses while the app is inactive. Gradient modes make list and form rows transparent so the animation covers the entire screen, including beneath Liquid Glass controls. Standard restores the native row backgrounds.

For visual QA, cycle all five choices in light and dark mode, including populated lists, search results, Queue actions, Account & Settings, and Now Playing. Check persistence after relaunch, VoiceOver's background value, and the Reduce Motion, Reduce Transparency, and Increase Contrast settings.
