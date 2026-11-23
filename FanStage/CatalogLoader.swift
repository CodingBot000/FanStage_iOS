import SwiftUI

@MainActor final class CatalogLoader: ObservableObject {
    enum State: Equatable { case loading, ready([Artist]), failed }
    @Published private(set) var state: State = .loading
    private var generation = 0
    private let fetch: @MainActor () async throws -> [Artist]
    init(fetch: @escaping @MainActor () async throws -> [Artist] = { Artist.all }) { self.fetch = fetch }
    func load() async {
        generation += 1
        let request = generation
        state = .loading
        do {
            let artists = try await fetch()
            guard !Task.isCancelled, request == generation else { return }
            state = .ready(artists)
        } catch {
            guard !Task.isCancelled, request == generation else { return }
            state = .failed
        }
    }
}

struct CatalogGate<Content: View>: View {
    @StateObject private var loader: CatalogLoader
    @State private var retryCount = 0
    let content: ([Artist]) -> Content
    init(@ViewBuilder content: @escaping ([Artist]) -> Content) {
        self.content = content
        #if DEBUG
        let mode = ProcessInfo.processInfo.environment["FANSTAGE_UI_TEST_CATALOG"]
        if mode == "fail_once" {
            var failed = false
            _loader = StateObject(wrappedValue: CatalogLoader {
                if !failed { failed = true; throw URLError(.cannotLoadFromNetwork) }
                return Artist.all
            })
            return
        }
        if mode == "empty" {
            _loader = StateObject(wrappedValue: CatalogLoader { [] })
            return
        }
        #endif
        _loader = StateObject(wrappedValue: CatalogLoader())
    }
    var body: some View {
        ZStack {
            switch loader.state {
            case .loading:
                ProgressView("Loading…").accessibilityIdentifier("catalog_loading")
            case .failed:
                VStack(spacing: 12) {
                    Text("Could not load content.")
                    Button("Try again") { retryCount += 1 }
                }.accessibilityIdentifier("catalog_error")
            case .ready(let artists):
                content(artists)
            }
        }.task(id: retryCount) { await loader.load() }
    }
}
