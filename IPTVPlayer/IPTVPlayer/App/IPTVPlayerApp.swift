import AVFoundation
import SwiftUI

@main
struct IPTVPlayerApp: App {
    @StateObject private var store = PlaylistStore()

    init() {
        // Cache maior para as capas e logos dos canais.
        URLCache.shared = URLCache(memoryCapacity: 64 * 1024 * 1024, diskCapacity: 512 * 1024 * 1024)
        // Som mesmo com o iPhone no modo silencioso, e áudio em segundo plano / Picture in Picture.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }

    var body: some Scene {
        WindowGroup {
            PlaylistsView()
                .environmentObject(store)
        }
    }
}
