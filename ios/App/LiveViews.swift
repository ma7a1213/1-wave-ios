import SwiftUI
import WebKit

struct CatalogRow: View {
    let item: Listing
    var body: some View {
        NavigationLink { CatalogDetail(item:item) } label: {
            HStack {
                Art(song:item.display,size:52)
                Caption(song:item.display)
            }
        }.accessibilityIdentifier("catalog-" + item.id)
    }
}

struct CatalogResults: View {
    let path: String
    var query = ""
    var parent: Listing?
    var refresh = 0
    @State private var items: [Listing] = []
    @State private var next: Int?
    @State private var issue: String?
    @State private var loading = true
    @State private var cursor = 0
    @State private var retry = 0

    var body: some View {
        Group {
            ForEach(items) { item in CatalogRow(item:item) }
            if loading { ProgressView().task { await loadPage() } }
            else if let issue {
                Text(issue).font(.footnote)
                Button("Try again") { retry += 1; loading = true }
            } else if let next { Button("Show more") { cursor = next; loading = true } }
            else if items.isEmpty { Text("No matches on Deezer").foregroundStyle(.secondary) }
        }
    }

    private func loadPage() async {
            let offset = cursor
            loading = true
            issue = nil
            do {
                let page = try await Catalog.shared.page(path,query:query,offset:offset,parent:parent,refresh:refresh > 0 || retry > 0)
                try Task.checkCancellation()
                var combined = offset == 0 ? [] : items
                var seen = Set(combined.map(\.id))
                combined.append(contentsOf:page.items.filter { seen.insert($0.id).inserted })
                items = combined
                next = page.next
            } catch {
                if Task.isCancelled { return }
                issue = error.localizedDescription
            }
            loading = false
    }
}

struct CatalogDetail: View {
    @EnvironmentObject private var p: Player
    let item: Listing
    @State private var refresh = 0
    @State private var matches: [Song] = []
    @State private var issue: String?
    @AppStorage("lastArtist") private var lastArtist = ""
    var body: some View {
        List {
            VStack(spacing:10) {
                Art(song:item.display,size:184)
                Text(item.title).font(.title2.bold())
                Text(item.artist).foregroundStyle(.secondary)
                if !item.album.isEmpty { Text(item.album).font(.subheadline) }
                Link("Open in Deezer",destination:item.link).buttonStyle(.borderedProminent)
                if let url = try? endpoint("https://music.youtube.com/search",["q":item.title + " " + item.artist]) {
                    Link("Find on YouTube Music",destination:url)
                }
            }.frame(maxWidth:.infinity).multilineTextAlignment(.center).listRowBackground(Color.clear)
            if item.kind == "track" {
                if !matches.isEmpty { Section("Play from your library") { Tracks(songs:matches) } }
                if let issue { Text(issue) }
                NavigationLink("Find live recordings") { Discover(scope:"Concerts",query:item.artist) }
                NavigationLink("Find open releases") { Discover(scope:"Albums",query:item.title) }
            } else if item.kind == "artist" {
                Section("Top songs") { CatalogResults(path:item.id + "/top",parent:item,refresh:refresh).id(refresh) }
                Section("Albums") { CatalogResults(path:item.id + "/albums",parent:item,refresh:refresh).id(refresh) }
                Section("Similar artists") { CatalogResults(path:item.id + "/related",refresh:refresh).id(refresh) }
            } else {
                Section("Songs") { CatalogResults(path:item.id + "/tracks",parent:item,refresh:refresh).id(refresh) }
            }
        }.scrollContentBackground(.hidden).background(Ground())
        .navigationTitle(item.kind.capitalized).navigationBarTitleDisplayMode(.inline)
        .refreshable { refresh += 1 }
        .task(id:refresh) {
            if item.kind == "artist" { lastArtist = item.number }
            guard item.kind == "track" else { return }
            let same: (Song) -> Bool = { song in
                song.title.localizedCaseInsensitiveCompare(item.title) == .orderedSame &&
                song.artist.localizedCaseInsensitiveCompare(item.artist) == .orderedSame
            }
            matches = p.library.tracks.values.filter(same)
            issue = nil
            guard let account = p.account else { return }
            do {
                let found = try await account.songs(item.title)
                try Task.checkCancellation()
                let known = Set(matches.map(\.id))
                matches += found.filter { !known.contains($0.id) && same($0) }
            } catch { if !Task.isCancelled { issue = error.localizedDescription } }
        }
    }
}

struct CatalogShelf: View {
    let title: String
    let path: String
    let refresh: Int
    @State private var items: [Listing] = []
    @State private var issue: String?
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            if !items.isEmpty || path != "editorial/0/releases" {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                NavigationLink("See all") {
                    List { CatalogResults(path:path) }.navigationTitle(title)
                }
            }
            if let issue { Text(issue).font(.footnote).foregroundStyle(.secondary) }
            if items.isEmpty && issue == nil { ProgressView() }
            ScrollView(.horizontal,showsIndicators:false) {
                LazyHStack(alignment:.top,spacing:16) {
                    ForEach(items) { row in
                        NavigationLink { CatalogDetail(item:row) } label: {
                            VStack(alignment:.leading) {
                                Art(song:row.display,size:138)
                                Text(row.title).font(.headline).lineLimit(2)
                                Text(row.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }.frame(width:138,alignment:.leading)
                        }.buttonStyle(.plain)
                    }
                }
            }
            }
        }.frame(minHeight:1).task(id:"\(path)-\(refresh)") {
            issue = nil
            do {
                let page = try await Catalog.shared.page(path,refresh:refresh > 0)
                try Task.checkCancellation()
                items = page.items
                if items.isEmpty { issue = "No current releases from Deezer." }
            } catch { if !Task.isCancelled { issue = error.localizedDescription } }
        }
    }
}

// Keep the official, visible player and all provider controls in the foreground.
private struct YouTubePlayer: UIViewRepresentable {
    let media: YouTube.Result

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame:.zero,configuration:configuration)
        let path = media.page.path == "/playlist" ? "videoseries?list=" + media.id + "&" : media.id + "?"
        guard let address = secure("https://www.youtube-nocookie.com/embed/" + path + "playsinline=1"),
              let identifier = Bundle.main.bundleIdentifier else { return view }
        var request = URLRequest(url:address)
        request.setValue("https://" + identifier.lowercased() + "/",forHTTPHeaderField:"Referer")
        view.load(request)
        return view
    }

    func updateUIView(_ uiView: WKWebView,context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView,coordinator: ()) {
        uiView.stopLoading()
        uiView.pauseAllMediaPlayback()
    }
}

struct YouTubeResults: View {
    @EnvironmentObject var player: Player
    @State private var selected: YouTube.Result?
    let query: String
    @State private var kind = "video"
    @State private var items: [YouTube.Result] = []
    @State private var token: String?
    @State private var next: String?
    @State private var issue: String?
    @State private var busy = false

    var body: some View {
        Section("YouTube") {
            if let media = YouTube.sharedMedia(query) {
                Button {
                    if player.playing { player.pause() }
                    selected = media
                } label: { Label(media.title,systemImage:"play.rectangle") }
                Link("Open in YouTube Music",destination:media.page)
            } else if let url = try? endpoint("https://music.youtube.com/search",["q":query]) {
                Link("Open YouTube Music search",destination:url)
            }
            NavigationLink("YouTube Data API settings") { YouTubeSettings() }
            if !query.isEmpty && YouTube.sharedMedia(query) == nil {
                Picker("Type",selection:$kind) {
                    Text("Songs and videos").tag("video")
                    Text("Artists").tag("channel")
                    Text("Playlists").tag("playlist")
                }.onChange(of:kind) { _ in token = nil }
            }
            ForEach(items) { result in
                let row = HStack {
                        AsyncImage(url:result.image) { image in image.resizable().scaledToFill() }
                            placeholder: { Color.secondary.opacity(0.1) }
                            .frame(width:66,height:48).clipped()
                        VStack(alignment:.leading) {
                            Text(result.title).lineLimit(2)
                            Text(result.author).font(.caption)
                        }
                    }
                if query.isEmpty || kind == "video" {
                    Button {
                        if player.playing { player.pause() }
                        selected = result
                    } label: { row }
                } else { Link(destination:result.page) { row } }
            }
            if busy { ProgressView() }
            if let issue { Text(issue) }
            if let next, !busy { Button("Show more") { token = next } }
        }
        .sheet(item:$selected) { result in
            NavigationStack {
                VStack(spacing:16) {
                    YouTubePlayer(media:result).aspectRatio(16/9,contentMode:.fit)
                    Text(result.title).font(.headline).multilineTextAlignment(.center)
                    Link("Open in YouTube Music",destination:result.page)
                    Spacer()
                }
                .navigationTitle("YouTube").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { selected = nil } }
            }
        }
        .task(id:[kind,token ?? "",query]) {
            if token == nil { items = []; next = nil }
            issue = nil
            guard YouTube.sharedMedia(query) == nil, let key = YouTube.key() else { busy = false; return }
            busy = true
            do {
                let (found,cursor) = try await YouTube.search(query,type:kind,token:token,key:key)
                try Task.checkCancellation()
                var seen = Set(items.map(\.id))
                items += found.filter { seen.insert($0.id).inserted }
                next = cursor
            } catch { if !Task.isCancelled { issue = error.localizedDescription } }
            if !Task.isCancelled { busy = false }
        }
    }
}
