import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            NavigationStack { CatalogGate { artists in DiscoverView(artists: artists) } }.tabItem { Label("Discover", systemImage: "sparkles") }
            NavigationStack { CatalogGate { artists in CommunityView(artists: artists) } }.tabItem { Label("Community", systemImage: "heart") }
            NavigationStack { CatalogGate { artists in MediaView(artists: artists) } }.tabItem { Label("Media", systemImage: "play.rectangle") }
            NavigationStack { MessagesView() }.tabItem { Label("Messages", systemImage: "bubble.left.and.bubble.right") }
        }
    }
}
struct Artwork: View {
    let artist: Artist
    var variant: String = "hero"
    var body: some View { Image("\(artist.image)_\(variant)").resizable().scaledToFill().clipped() }
}
struct DiscoverView: View {
    let artists: [Artist]
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 20) {
            Text("Find your moment").font(.largeTitle.bold())
            Text("Meet your favorite artists, live and together.").foregroundStyle(.secondary)
            Text("Communities").font(.headline)
            ScrollView(.horizontal, showsIndicators: false) { HStack { ForEach(artists) { artist in NavigationLink { CommunityView(artist: artist) } label: { VStack { Artwork(artist: artist, variant: "cover").frame(width: 68, height: 68).clipShape(Circle()); Text(artist.name).font(.caption) }.foregroundStyle(.primary) } } } }
            HStack { Text("LIVE NOW").font(.headline); Spacer(); Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.red) }
            ForEach(artists) { artist in
                NavigationLink { LiveView(artist: artist) } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Artwork(artist: artist).frame(height: 185).clipShape(RoundedRectangle(cornerRadius: 18))
                        HStack { Text("LIVE").font(.caption.bold()).foregroundStyle(.red); Text(artist.name).foregroundStyle(.secondary) }
                        Text(LocalizedStringKey(artist.roomTitle)).font(.headline).foregroundStyle(.primary)
                    }
                }.buttonStyle(.plain)
            }
            NavigationLink("Watch a replay") { ReplayView(title: "Replay") }.font(.headline)
            NavigationLink {
                LiveView(artist: Artist(id: "benchmark", name: "FanStage", image: "paper_lantern", roomID: "benchmark", roomTitle: "Synthetic test video"))
            } label: { Label("Benchmark · test video", systemImage: "waveform.path.ecg") }
            Text("Made for your moment").font(.title2.bold())
            Text("Discover stories from artists you love.").foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) { HStack { ForEach(artists) { artist in
                NavigationLink { LiveView(artist: artist) } label: { VStack(alignment: .leading) { Artwork(artist: artist, variant: "cover").frame(width: 150, height: 110).clipShape(RoundedRectangle(cornerRadius: 12)); Text(LocalizedStringKey(artist.roomTitle)).font(.headline); Text(artist.name).font(.caption) }.foregroundStyle(.primary).frame(width: 150, alignment: .leading) }
            } } }
        }.padding(20) }.background(Color.canvas).navigationTitle("FanStage")
    }
}
struct CommunityView: View {
    @EnvironmentObject var store: FanStore
    var artist: Artist? = nil
    var artists: [Artist] = Artist.all
    @State private var selectedTab = 0
    private var visiblePosts: [Post] {
        store.posts.filter { post in
            artists.contains(where: { $0.id == post.artist.id }) && (artist == nil || post.artist.id == artist?.id)
        }
    }
    var body: some View {
        ScrollView { LazyVStack(spacing: 18) {
            if artist == nil { ScrollView(.horizontal, showsIndicators: false) { HStack { ForEach(artists) { item in NavigationLink(item.name) { CommunityView(artist: item) }.buttonStyle(.bordered) } } } }
            if let artist {
                ZStack(alignment: .bottomLeading) {
                    Artwork(artist: artist, variant: "cover").frame(height: 240).clipped()
                    LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .center, endPoint: .bottom)
                    HStack(spacing: 12) {
                        Artwork(artist: artist).frame(width: 60, height: 60).clipShape(Circle())
                        VStack(alignment: .leading) { Text(artist.name).font(.title2.bold()); Text("Community").font(.caption.bold()) }.foregroundStyle(.white)
                    }.padding(16)
                }.frame(height: 240).clipShape(RoundedRectangle(cornerRadius: 24))
                Picker("Community sections", selection: $selectedTab) { Text("Posts").tag(0); Text("Notices").tag(1) }.pickerStyle(.segmented)
            }
            if artist != nil && selectedTab == 1 {
                VStack(alignment: .leading, spacing: 8) { Text("Welcome to the community").font(.headline); Text("This is a fictional community for the local demo.") }.frame(maxWidth: .infinity, alignment: .leading).padding().background(.white, in: RoundedRectangle(cornerRadius: 20))
            } else {
                if visiblePosts.isEmpty {
                    Text("No posts yet.").foregroundStyle(.secondary).accessibilityIdentifier("community_empty")
                }
                ForEach(visiblePosts) { post in
                    NavigationLink { PostView(id: post.id) } label: { PostCard(post: post) }.buttonStyle(.plain)
                }
            }
        }.padding(20) }.background(Color.canvas).navigationTitle(artist?.name ?? "Community")
    }
}
struct PostCard: View {
    let post: Post
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(post.artist.name).font(.headline)
            Artwork(artist: post.artist, variant: "feed_01").frame(height: 250).clipShape(RoundedRectangle(cornerRadius: 14))
            Text("A little moment from our world.")
            Label("\(post.comments.count)", systemImage: post.liked ? "heart.fill" : "heart").foregroundStyle(Color.plum)
        }.padding().background(.white, in: RoundedRectangle(cornerRadius: 20))
    }
}
struct PostView: View {
    @EnvironmentObject var store: FanStore
    let id: String
    @State private var text = ""
    var body: some View {
        if let post = store.posts.first(where: { $0.id == id }) {
            ScrollView { VStack(alignment: .leading, spacing: 16) {
                PostCard(post: post)
                Button { store.toggleLike(id) } label: { Label(post.liked ? "Liked" : "Like", systemImage: post.liked ? "heart.fill" : "heart") }
                NavigationLink("See artist") { CommunityView(artist: post.artist) }
                Text("Comments").font(.headline)
                ForEach(Array(post.comments.enumerated()), id: \.offset) { _, comment in Text(comment) }
                HStack { TextField("Add a comment", text: $text); Button("Send") { store.comment(id, text: text); text = "" } }
            }.padding() }.navigationTitle("Post")
        } else {
            Text("No posts yet.").foregroundStyle(.secondary).navigationTitle("Post")
        }
    }
}
struct MediaView: View {
    let artists: [Artist]
    @State private var filter = 0
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 20) {
            Text("Videos & moments").font(.largeTitle.bold())
            Picker("Filter", selection: $filter) { Text("All").tag(0); Text("LIVE").tag(1); Text("Replay").tag(2) }.pickerStyle(.segmented)
            if filter != 1 { NavigationLink { ReplayView(title: "Replay") } label: { Label("Watch replay", systemImage: "play.circle.fill").font(.title2.bold()) } }
            #if DEBUG
            if filter != 1 {
                Text("Local server video streaming").font(.headline)
                Text("Local videos require the demo media server on this device's loopback address.").font(.caption).foregroundStyle(.secondary)
                ForEach(1...7, id: \.self) { index in
                    let name = String(format: "demo-%02d.mp4", index)
                    let title = String(format: "Video %02d", index)
                    NavigationLink { ReplayView(title: title, sourceURL: URL(string: "http://127.0.0.1:18765/demo-media/\(name)")) } label: { Label(title, systemImage: "play.rectangle").frame(maxWidth: .infinity, alignment: .leading) }
                }
            }
            #endif
            if filter != 2 { ForEach(artists) { artist in NavigationLink { LiveView(artist: artist) } label: {
                HStack { Artwork(artist: artist, variant: "cover").frame(width: 90, height: 90).clipShape(RoundedRectangle(cornerRadius: 12)); VStack(alignment: .leading) { Text(LocalizedStringKey(artist.roomTitle)).font(.headline); Text(artist.name).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "play.circle") }.foregroundStyle(.primary)
            } } }
        }.padding(20) }.background(Color.canvas).navigationTitle("Media")
    }
}
struct MessagesView: View {
    @EnvironmentObject var store: FanStore
    var body: some View { List(Artist.all) { artist in NavigationLink { ConversationView(artist: artist) } label: {
        HStack { Artwork(artist: artist, variant: "cover").frame(width: 56, height: 56).clipShape(Circle()); VStack(alignment: .leading) { Text(artist.name).font(.headline); Text(store.conversations[artist.id]?.last?.isOwn == false && store.conversations[artist.id]?.last?.text == "Welcome to our space!" ? String(localized: "Welcome to our space!") : (store.conversations[artist.id]?.last?.text ?? "")).foregroundStyle(.secondary) }; Spacer(); if store.unreadArtists.contains(artist.id) { Text("Unread").font(.caption).foregroundStyle(Color.plum) } }
    } }.navigationTitle("Messages") }
}
struct ConversationView: View {
    @EnvironmentObject var store: FanStore
    let artist: Artist
    @State private var text = ""
    var body: some View {
        ScrollView { LazyVStack(alignment: .leading, spacing: 12) { ForEach(store.conversations[artist.id] ?? []) { message in
            HStack { if message.isOwn { Spacer() }; Text(!message.isOwn && message.text == "Welcome to our space!" ? String(localized: "Welcome to our space!") : message.text).padding(12).background(message.isOwn ? Color.plum.opacity(0.18) : Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 16)); if !message.isOwn { Spacer() } }
        } }.padding() }.safeAreaInset(edge: .bottom) { HStack { TextField("Message", text: $text); Button("Send") { store.send(artist, text: text); text = "" } }.padding().background(.bar) }.navigationTitle(artist.name).navigationBarTitleDisplayMode(.inline).onAppear { store.markRead(artist) }
    }
}
