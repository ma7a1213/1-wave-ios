import SwiftUI
import UniformTypeIdentifiers

struct Home: View {
    @EnvironmentObject var p: Player
    @AppStorage("font") var font = "Figtree"
    @Environment(\.scenePhase) private var phase
    @AppStorage("lastArtist") var lastArtist = ""
    @State private var revision = 0
    @State private var records: [Record] = []
    @State private var issue: String?
    @State private var importing = false
    private var greeting: String {
        switch Calendar.current.component(.hour, from:Date()) {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }
    var body: some View {
        ScrollView {
            LazyVStack(alignment:.leading, spacing:22) {
                HStack {
                    NavigationLink { About() } label: {
                        HStack {
                            Image("Badge").resizable().frame(width:34,height:34).clipShape(RoundedRectangle(cornerRadius:9))
                            VStack { Text("1-wave").font(.headline); Text("Community").font(.caption2) }
                        }.padding(6).background(.thinMaterial,in:Capsule())
                    }
                    Spacer()
                    Button { importing = true } label: { Image(systemName:"square.and.arrow.down").frame(width:44,height:44) }
                        .accessibilityLabel("Import music")
                    NavigationLink { Numbers() } label: { Image(systemName:"chart.bar.fill").frame(width:44,height:44) }.accessibilityLabel("Statistics")
                    NavigationLink { SettingsView() } label: { Image(systemName:"gearshape").frame(width:44,height:44).background(.thinMaterial,in:Circle()) }.accessibilityLabel("Settings")
                }.foregroundStyle(.primary)
                Text(greeting + "  🙂").font(.custom(font,size:32,relativeTo:.largeTitle).weight(.heavy)).minimumScaleFactor(0.72).lineLimit(1)
                if let song = p.library.current {
                    VStack {
                        HStack {
                            Art(song:song,size:68)
                            VStack(alignment:.leading) {
                                Text(p.playing ? "PLAYING" : "PAUSED").font(.caption2.bold()).tracking(1.3)
                                Caption(song:song)
                            }
                            Heart(song:song)
                            Menu { TrackActions(song:song) } label: { Image(systemName:"ellipsis").frame(width:36,height:44) }
                        }
                        Transport()
                    }.padding(14).raised()
                }
                HStack(spacing:10) {
                    quick("Liked","heart.fill",p.library.favorites) { SongList(title:"Liked songs", ids:p.library.favorites) }
                    quick("Queued","music.note.list",p.library.queue) { UpNext() }
                    quick("Downloads","arrow.down.circle.fill",Array(p.library.files.keys)) { Downloads() }
                }
                if !p.library.lists.isEmpty {
                    Text("Your playlists").font(.title2.bold())
                    ScrollView(.horizontal,showsIndicators:false) {
                        HStack(alignment:.top,spacing:16) {
                            ForEach(p.library.lists) { list in
                                NavigationLink { PlaylistView(id:list.id) } label: {
                                    VStack(alignment:.leading) {
                                        if let song = p.library.resolve(list.songs).first { Art(song:song,size:138) }
                                        else { Image(systemName:"music.note.list").font(.largeTitle).frame(width:138,height:138).raised() }
                                        Text(list.name).font(.headline).lineLimit(2)
                                    }.frame(width:138)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                ArtistShelf()
                if !p.library.history.isEmpty { RecentShelf() }
                CatalogShelf(title:"Trending on Deezer",path:"chart/0/tracks",refresh:revision)
                CatalogShelf(title:"New releases · Deezer",path:"editorial/0/releases",refresh:revision)
                if UInt64(lastArtist) != nil {
                    CatalogShelf(title:"Similar artists",path:"artist/" + lastArtist + "/related",refresh:revision)
                }
                Text("New releases · Internet Archive").font(.title2.bold())
                if let issue { Text(issue).foregroundStyle(.secondary); Button("Try again") { Task { await refresh() } } }
                else if records.isEmpty { ProgressView() }
                else {
                    ScrollView(.horizontal, showsIndicators:false) {
                        LazyHStack(alignment:.top, spacing:16) {
                            ForEach(records) { record in
                                NavigationLink { Album(record:record) } label: {
                                    VStack(alignment:.leading) {
                                        Art(song:record.display,size:138)
                                        Text(record.title).font(.headline).lineLimit(2)
                                        Text(record.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }.frame(width:138,alignment:.leading)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                NavigationLink("Explore concerts") { Discover(scope:"Concerts") }
                NavigationLink("Classical recordings") { Discover(scope:"Commons") }
            }.padding()
        }
        .background(Ground()).toolbar(.hidden,for:.navigationBar)
        .task(id:phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(nanoseconds:900_000_000_000)
            }
        }
        .refreshable { await refresh() }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.audio,.json,.commaSeparatedText,.plainText,.xml,.propertyList],allowsMultipleSelection:true) { result in
            Task { await p.receive(result) }
        }
    }

    func refresh() async {
        revision += 1
        let current = revision
        issue = nil
        do {
            let releases = try await Record.search("",concerts:false,latest:true)
            guard current == revision, !Task.isCancelled else { return }
            records = releases
            if records.isEmpty { issue = "No new releases found." }
        } catch { if !Task.isCancelled { issue = error.localizedDescription } }
    }

    func quick<V:View>(_ title: String,_ symbol: String,_ ids: [String],@ViewBuilder destination: () -> V) -> some View {
        NavigationLink(destination:destination()) {
            VStack(alignment:.leading,spacing:6) {
                HStack {
                    Image(systemName:symbol).foregroundStyle(.tint).frame(width:32,height:32).background(.tint.opacity(0.12),in:Circle())
                    Spacer(minLength:0)
                    if let id = ids.first, let song = p.library.tracks[id] { Art(song:song,size:30) }
                }
                Text(title).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                Text("\(ids.count) songs").font(.caption).foregroundStyle(.secondary)
            }.padding(10).frame(maxWidth:.infinity,alignment:.leading).raised()
        }.buttonStyle(.plain)
    }
}

struct Raised: ViewModifier {
    @AppStorage("glass") var glass = true
    func body(content: Content) -> some View {
        let style = glass ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(Color(uiColor:.secondarySystemGroupedBackground))
        content.background(style,in:RoundedRectangle(cornerRadius:23,style:.continuous))
            .overlay { RoundedRectangle(cornerRadius:23).stroke(.white.opacity(0.28)) }
            .shadow(color:.black.opacity(0.13),radius:7,y:4)
    }
}

extension View {
    func raised() -> some View { modifier(Raised()) }
}

struct ArtistShelf: View {
    @EnvironmentObject var p: Player
    var body: some View {
        let groups = Dictionary(grouping:p.library.tracks.values.filter { $0.source != .radio }, by:\.artist)
        if !groups.isEmpty {
            Text("Your artists").font(.title2.bold())
            ScrollView(.horizontal,showsIndicators:false) {
                LazyHStack(alignment:.top,spacing:14) {
                    ForEach(groups.keys.sorted().prefix(20),id:\.self) { name in
                        if let songs = groups[name], let first = songs.first {
                            NavigationLink { SongList(title:name,ids:songs.map(\.id)) } label: {
                                VStack {
                                    Art(song:first,size:74).clipShape(Circle())
                                    Text(name).font(.caption).lineLimit(2)
                                }.frame(width:84)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

struct RecentShelf: View {
    @EnvironmentObject var p: Player
    var body: some View {
        Text("Play it again").font(.title2.bold())
        ScrollView(.horizontal,showsIndicators:false) {
            LazyHStack(alignment:.top,spacing:14) {
                ForEach(p.library.resolve(Array(p.library.history.prefix(18)))) { song in
                    Button { p.play([song]) } label: {
                        VStack(alignment:.leading) { Art(song:song,size:104); Caption(song:song) }.frame(width:104)
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

extension Record {
    var display: Song { Song(id:id,title:title,artist:artist,source:.archive,art:art) }
}

struct Album: View {
    @EnvironmentObject var p: Player
    let record: Record
    @State var songs: [Song] = []
    @State var issue: String?
    var body: some View {
        List {
            VStack(spacing:12) {
                Art(song:record.display,size:190)
                Text(record.title).font(.title2.bold())
                Text(record.artist)
                if let song = songs.first, let page = song.page {
                    Link(song.licence ?? "Credits",destination:page)
                    Button("Play album") { p.play(songs) }.buttonStyle(.borderedProminent)
                }
            }.frame(maxWidth:.infinity).multilineTextAlignment(.center).listRowBackground(Color.clear)
            if let issue { Text(issue) }
            else if songs.isEmpty { ProgressView() }
            Tracks(songs:songs)
        }.scrollContentBackground(.hidden).background(Ground())
        .task {
            do {
                songs = try await record.songs()
                if songs.isEmpty { issue = "No playable recordings." }
            } catch { issue = error.localizedDescription }
        }
    }
}

struct Discover: View {
    @EnvironmentObject var p: Player
    @State var scope = "All"
    @State var query = ""
    @State private var hasYouTubeKey = false
    @State private var selection = ""
    @State private var songs: [Song] = []
    @State private var albums: [Record] = []
    @State private var busy = false
    @State private var issue: String?
    @State private var page = 1
    @State private var more = false
    @State private var version = 0
    private let scopes = ["All","Songs","Artists","Releases","Playlists","YouTube","Recordings","Albums","Concerts","Commons","Server","Library"]

    var body: some View {
        List {
            Picker("Search in",selection:$scope) {
                ForEach(scopes,id:\.self) { Text($0) }
            }
            if ["All","Library"].contains(scope) && query.isEmpty {
                if !p.library.history.isEmpty { RecentShelf() }
                Section("Go to") {
                    NavigationLink("Liked songs") { SongList(title:"Liked songs",ids:p.library.favorites) }
                    NavigationLink("Downloads") { Downloads() }
                    NavigationLink("Radio") { Stations() }
                    NavigationLink("Playlists") { CollectionView() }
                }
            }
            if scope == "Server" {
                if let account = p.account {
                    NavigationLink("Server albums and playlists") { ServerBrowser(account:account) }
                } else { NavigationLink("Connect Navidrome or Subsonic") { ServerView() } }
            }
            if scope == "YouTube" && !busy { YouTubeResults(query:selection).id(version) }
            if !songs.isEmpty { Section(scope == "All" ? "Your music" : scope) { Tracks(songs:songs) } }
            if let issue { Text(issue).foregroundStyle(.secondary) }
            if busy { ProgressView() }
            if !selection.isEmpty || !busy { online.id(version) }
            if !albums.isEmpty {
                Section("Internet Archive") {
                    ForEach(albums) { record in
                        NavigationLink { Album(record:record) } label: {
                            HStack { Art(song:record.display,size:54); Caption(song:record.display) }
                        }
                    }
                }
            }
            if more && !busy { Button("Show more") { page += 1 } }
        }.scrollContentBackground(.hidden).background(Ground())
        .searchable(text:$query,prompt:"Songs, artists, albums, playlists")
        .task(id:[scope,query,p.account?.identity ?? "",String(p.library.tracks.count)]) {
            page = 1
            songs = []
            albums = []
            selection = ""
            issue = nil
            more = false
            busy = true
            do { try await Task.sleep(nanoseconds:450_000_000) } catch { return }
            hasYouTubeKey = YouTube.key() != nil
            selection = query.trimmingCharacters(in:.whitespacesAndNewlines)
            version += 1
            await search(1)
        }
        .task(id:page) { if page > 1 { await search(page) } }
        .refreshable {
            page = 1
            version += 1
            await search(1)
        }
    }

    @ViewBuilder private var online: some View {
        if scope == "All" && YouTube.sharedMedia(selection) != nil {
            YouTubeResults(query:selection)
        } else if let path = Catalog.selection(selection), scope == "All" {
            Section("Deezer") { CatalogResults(path:path,refresh:version) }
        } else if scope == "All" && !selection.isEmpty {
            Section("YouTube") {
                if hasYouTubeKey {
                    NavigationLink("YouTube songs and videos") { Discover(scope:"YouTube",query:selection).navigationTitle("YouTube") }
                } else { YouTubeSites(query:selection) }
            }
            Section("Deezer") { CatalogResults(path:"search",query:selection,refresh:version) }
            Section("More results") {
                ForEach(["Artists","Releases","Playlists","YouTube","Concerts","Commons"],id:\.self) { kind in
                    NavigationLink(kind) { Discover(scope:kind,query:selection).navigationTitle(kind) }
                }
            }
        } else if let kind = ["Songs":"track","Artists":"artist","Releases":"album","Playlists":"playlist"][scope] {
            let path = selection.isEmpty ? "chart/0/" + kind + "s" : "search/" + kind
            Section("Deezer") { CatalogResults(path:path,query:selection,refresh:version) }
        }
    }

    func search(_ requestedPage: Int) async {
        let term = selection
        let ticket = version
        let source = scope
        busy = true
        issue = nil
        defer { if !Task.isCancelled && ticket == version { busy = false } }
        do {
            var found: [Song] = []
            var records: [Record] = []
            var hasMore = false
            switch source {
            case "Albums","Concerts","Recordings":
                records = try await Record.search(term,concerts:source == "Concerts",page:requestedPage,recordings:source == "Recordings")
                hasMore = !records.isEmpty
            case "Server":
                found = try await p.account?.songs(term,offset:(requestedPage-1)*60) ?? []
                hasMore = !term.isEmpty && found.count == 60
            case "Commons":
                found = try await Directory.commons(term,offset:(requestedPage-1)*40)
                hasMore = !found.isEmpty
            case "Library","All":
                let snapshot = p.library
                if requestedPage == 1 {
                    found = await Task.detached {
                        snapshot.tracks.values.filter {
                            $0.matches(term) || snapshot.lyrics[$0.id]?.localizedCaseInsensitiveContains(term) == true
                        }.sorted { $0.title < $1.title }
                    }.value
                }
                if source == "All" && !term.isEmpty && secure(term) == nil {
                    if let account = p.account, requestedPage == 1 {
                        let server = try? await account.songs(term)
                        found += server ?? []
                    }
                    do {
                        records = try await Record.search(term,concerts:false,page:requestedPage,recordings:true)
                        hasMore = !records.isEmpty
                    } catch {
                        if !Task.isCancelled && ticket == version { issue = "Internet Archive · " + error.localizedDescription }
                    }
                }
            default: return
            }
            try Task.checkCancellation()
            guard ticket == version else { return }
            var combined = requestedPage == 1 ? [] : songs
            var seen = Set(combined.map(\.id))
            combined += found.filter { seen.insert($0.id).inserted }
            songs = combined
            var results = requestedPage == 1 ? [] : albums
            var ids = Set(results.map(\.id))
            results += records.filter { ids.insert($0.id).inserted }
            albums = results
            more = hasMore
            if source != "All" && songs.isEmpty && albums.isEmpty && !term.isEmpty { issue = "No matches in \(scope)." }
        } catch {
            if !Task.isCancelled && ticket == version {
                issue = error.localizedDescription
                if requestedPage > 1 { more = false }
            }
        }
    }
}

struct Stations: View {
    @EnvironmentObject var p: Player
    @State private var query = ""
    @State private var stations: [Song] = []
    @State private var adding = false
    @State private var name = ""
    @State private var address = ""
    @State private var offline = false
    @State private var lossless = false
    var body: some View {
        List {
            Section("Presets") {
                Tracks(songs:p.library.resolve(p.library.favorites).filter { $0.source == .radio })
                Button { adding = true } label: { Label("Add a station",systemImage:"plus") }
            }
            Toggle("FLAC only",isOn:$lossless)
            Section(offline ? "Bundled stations" : "Stations") {
                if stations.isEmpty { Text("No matching stations") }
                Tracks(songs:stations)
            }
        }
        .scrollContentBackground(.hidden).background(Ground())
        .searchable(text:$query,prompt:"Station, country, genre")
        .task(id:query + String(lossless)) {
            let text = query
            let local = await Task.detached { Directory.stations.filter { $0.matches(text) } }.value
            guard !Task.isCancelled else { return }
            let filter: (Song) -> Bool = { !lossless || $0.quality.uppercased().contains("FLAC") }
            stations = Array(local.filter(filter).prefix(200))
            offline = true
            do {
                try await Task.sleep(nanoseconds:500_000_000)
                let found = try await Directory.radio(text,lossless:lossless).filter(filter)
                try Task.checkCancellation()
                if !found.isEmpty { stations = found; offline = false }
            } catch { /* Keep the bundled directory. */ }
        }
        .alert("Add a station",isPresented:$adding) {
            TextField("Name",text:$name)
            TextField("HTTPS stream URL",text:$address).textInputAutocapitalization(.never)
            Button("Save") {
                guard let remote = secure(address), !name.isEmpty else { p.error = "Enter a name and HTTPS stream."; return }
                let song = Song(id:remote.absoluteString,title:name,artist:"Added by you",source:.radio,remote:remote)
                if !p.library.favorites.contains(song.id) { p.favorite(song) }
                address = ""
                name = ""
            }
            Button("Cancel",role:.cancel) {}
        }
    }
}
