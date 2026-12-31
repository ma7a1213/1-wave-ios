import SwiftUI
import UniformTypeIdentifiers
import WaveCore

struct CollectionView: View {
    @EnvironmentObject var p: Player
    @State private var importing = false
    @State private var adding = false
    @State private var title = ""
    var body: some View {
        List {
            Section {
                Button { importing = true } label: { Label("Import music or playlist",systemImage:"square.and.arrow.down") }
                NavigationLink { SongList(title:"Liked songs",ids:p.library.favorites) } label: { Label("Liked songs",systemImage:"heart.fill") }
                NavigationLink { UpNext() } label: { Label("Queued songs",systemImage:"music.note.list") }
                NavigationLink { Downloads() } label: { Label("Downloads and files",systemImage:"arrow.down.circle.fill") }
                NavigationLink { SongList(title:"Recently played",ids:p.library.history) } label: { Label("Recently played",systemImage:"clock") }
                NavigationLink("Artists") { Groups(artists:true) }
                NavigationLink("Albums") { Groups(artists:false) }
                NavigationLink("In numbers") { Numbers() }
            }
            Section("Playlists") {
                Button("New playlist") { adding = true }
                ForEach(p.library.lists) { list in
                    NavigationLink { PlaylistView(id:list.id) } label: {
                        HStack { Text(list.name); Spacer(); Text("\(list.songs.count)").foregroundStyle(.secondary) }
                    }
                }.onDelete { p.library.lists.remove(atOffsets:$0); p.save() }
            }
        }.scrollContentBackground(.hidden).background(Ground())
        .fileImporter(isPresented:$importing,allowedContentTypes:[.audio,.json,.commaSeparatedText,.plainText,.xml,.propertyList],allowsMultipleSelection:true) { result in
            Task { await p.receive(result) }
        }
        .alert("New playlist",isPresented:$adding) {
            TextField("Name",text:$title)
            Button("Create") {
                if !title.isEmpty { p.library.lists.append(Playlist(name:title)); p.save(); title = "" }
            }
            Button("Cancel",role:.cancel) {}
        }
    }
}

struct Groups: View {
    @EnvironmentObject var p: Player
    let artists: Bool
    @State private var query = ""
    var body: some View {
        let groups = Dictionary(grouping:p.library.tracks.values) { artists ? $0.artist : $0.album }
        List(groups.keys.sorted().filter { !$0.isEmpty && (query.isEmpty || $0.localizedCaseInsensitiveContains(query)) },id:\.self) { name in
            let ids = (groups[name] ?? []).sorted { $0.title < $1.title }.map(\.id)
            NavigationLink(name) { SongList(title:name,ids:ids) }
        }.navigationTitle(artists ? "Artists" : "Albums").searchable(text:$query)
    }
}

struct SongList: View {
    @EnvironmentObject var p: Player
    let title: String
    let ids: [String]
    @State private var query = ""
    @State private var sort = "Original"
    var body: some View {
        let songs = p.library.resolve(ids).filter { $0.matches(query) }
        List {
            Picker("Sort",selection:$sort) { ForEach(["Original","Title","Artist"],id:\.self) { Text($0) } }
            if songs.isEmpty { Text("No songs yet") }
            Tracks(songs:sort == "Original" ? songs : songs.sorted { sort == "Title" ? $0.title < $1.title : $0.artist < $1.artist })
        }.navigationTitle(title).searchable(text:$query)
    }
}

struct PlaylistView: View {
    @EnvironmentObject var p: Player
    let id: UUID
    @State private var document: PlaylistDocument?
    @State private var exporting = false
    @State private var adding = false
    var body: some View {
        if let index = p.library.lists.firstIndex(where:{ $0.id == id }) {
            let list = p.library.lists[index]
            let songs = p.library.resolve(list.songs)
            List {
                TextField("Playlist name",text:$p.library.lists[index].name).onSubmit { p.save() }
                Button("Add songs") { adding = true }
                if !songs.isEmpty {
                    Button("Play playlist") { p.play(songs) }
                    Button("Export 1-Wave playlist") {
                        do { document = try PlaylistDocument(Transfer(list,library:p.library)); exporting = true }
                        catch { p.error = error.localizedDescription }
                    }
                }
                ForEach(songs.indices,id:\.self) { i in
                    Button { p.play(songs,at:i) } label: { Caption(song:songs[i]) }.buttonStyle(.plain)
                }
                .onMove { offsets,to in p.library.lists[index].songs.move(fromOffsets:offsets,toOffset:to); p.save() }
                .onDelete { p.library.lists[index].songs.remove(atOffsets:$0); p.save() }
            }.navigationTitle(list.name).toolbar { EditButton() }.onDisappear { p.save() }
            .sheet(isPresented:$adding) {
                NavigationStack {
                    List(p.library.tracks.values.sorted { $0.title < $1.title }) { song in
                        Button { p.add(song,to:id) } label: {
                            HStack { Caption(song:song); if list.songs.contains(song.id) { Image(systemName:"checkmark") } }
                        }
                    }.navigationTitle("Add songs").toolbar { Button("Done") { adding = false } }
                }
            }
            .fileExporter(isPresented:$exporting,document:document,contentType:.json,defaultFilename:list.name) { result in
                if case let .failure(error) = result { p.error = error.localizedDescription }
            }
        }
    }
}

struct Downloads: View {
    @EnvironmentObject var p: Player
    @State private var removal: Song?
    @State private var bytes: Int64 = 0
    var body: some View {
        let files = p.library.resolve(Array(p.library.files.keys)).sorted { $0.title < $1.title }
        List {
            Section("Transfers") {
                ForEach(p.library.resolve(Array(p.progress.keys)),id:\.id) { song in
                    HStack {
                        Caption(song:song)
                        ProgressView(value:p.progress[song.id] ?? 0)
                        Button("Cancel") { p.finish(song.id) }
                    }
                }
                ForEach(p.library.resolve(Array(p.failed))) { song in
                    HStack { Caption(song:song); Button("Retry") { p.download(song) } }
                }
            }
            Section(ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file)) {
                ForEach(files.indices,id:\.self) { i in
                    Button { p.play(files,at:i) } label: {
                        HStack { Art(song:files[i],size:48); Caption(song:files[i]) }
                    }.buttonStyle(.plain).swipeActions {
                        Button("Delete",role:.destructive) { removal = files[i] }
                    }.contextMenu { TrackActions(song:files[i]) }
                }
            }
        }.navigationTitle("Downloads and files")
        .task(id:files.count) {
            let names = Array(p.library.files.values)
            bytes = await Task.detached {
                names.reduce(Int64(0)) { sum,name in
                    let size = try? Library.root.appendingPathComponent(name).resourceValues(forKeys:[.fileSizeKey]).fileSize
                    return sum + Int64(size ?? 0)
                }
            }.value
        }
        .confirmationDialog("Delete this local copy?",isPresented:Binding(get:{ removal != nil },set:{ if !$0 { removal = nil } }),presenting:removal) { song in
            Button("Delete \(song.title)",role:.destructive) { p.removeFile(song) }
        }
    }
}

struct Numbers: View {
    @EnvironmentObject var p: Player
    var body: some View {
        List {
            Section("Listening time") {
                ForEach(p.library.byDay.keys.sorted().reversed(),id:\.self) { day in
                    let seconds = p.library.byDay[day] ?? 0
                    LabeledContent(day,value:Duration.seconds(seconds).formatted(.time(pattern:.hourMinuteSecond)))
                }
            }
            Section("Most played") {
                ForEach(p.library.plays.keys.sorted { p.library.plays[$0,default:0] > p.library.plays[$1,default:0] },id:\.self) { id in
                    if let song = p.library.tracks[id] {
                        HStack { Caption(song:song); Text("\(p.library.plays[id,default:0])") }
                    }
                }
            }
            Button("Clear listening history",role:.destructive) {
                p.library.history = []
                p.library.byDay = [:]
                p.library.plays = [:]
                p.save()
            }
        }.navigationTitle("In numbers")
    }
}

struct ServerView: View {
    @EnvironmentObject var p: Player
    @State private var address = ""
    @State private var user = ""
    @State private var password = ""
    @State private var busy = false
    var body: some View {
        Form {
            if let account = p.account {
                Text(account.address)
                NavigationLink("Browse music") { Discover(scope:"Server") }
                Button("Disconnect",role:.destructive) {
                    do { try Account.store(nil); p.account = nil }
                    catch { p.error = error.localizedDescription }
                }
            }
            Section("Navidrome or Subsonic") {
                TextField("HTTPS server URL",text:$address).keyboardType(.URL)
                TextField("Username",text:$user)
                SecureField("Password",text:$password)
                Button(busy ? "Connecting…" : "Connect") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            let account = Account(address:address,user:user,password:password)
                            _ = try await account.ask("ping")
                            try Account.store(account)
                            p.account = account
                            password = ""
                        } catch { p.error = error.localizedDescription }
                    }
                }.disabled(busy)
            }.textInputAutocapitalization(.never).autocorrectionDisabled()
        }.navigationTitle("Your music server")
    }
}

struct ServerBrowser: View {
    let account: Account
    @State private var mode = "New releases"
    @State private var query = ""
    @State private var collections: [ServerCollection] = []
    @State private var nextOffset: Int?
    @State private var issue: String?
    @State private var loading = false
    var body: some View {
        List {
            Picker("Show",selection:$mode) {
                ForEach(["New releases","Recently played","Most played","Albums","Playlists"],id:\.self) { Text($0) }
            }
            if loading { ProgressView() }
            if let issue { Text(issue) }
            ForEach(collections) { row in
                let song = Song(id:account.identity + ":" + row.id,title:row.title,artist:row.artist,source:.server,coverID:row.coverID)
                if song.matches(query) {
                    NavigationLink {
                        ServerAlbum(account:account,collection:row)
                    } label: {
                        HStack { Art(song:song,size:52); Caption(song:song) }
                    }
                }
            }
            if let offset = nextOffset, !loading {
                Button("Show more albums") {
                    let filter = mode
                    loading = true
                    Task {
                        defer { if filter == mode { loading = false } }
                        do {
                            let rows = try await account.collections(filter,offset:offset)
                            guard filter == mode else { return }
                            let known = Set(collections.map(\.id))
                            collections += rows.filter { !known.contains($0.id) }
                            nextOffset = rows.count == 100 ? offset+100 : nil
                        } catch { issue = error.localizedDescription }
                    }
                }
            }
        }.navigationTitle("Music server").searchable(text:$query)
        .task(id:mode) {
            loading = true
            issue = nil
            collections = []
            do {
                let found = try await account.collections(mode)
                try Task.checkCancellation()
                collections = found
                nextOffset = mode != "Playlists" && found.count == 100 ? 100 : nil
                if found.isEmpty { issue = "No collections found." }
            } catch { if Task.isCancelled { return }; issue = error.localizedDescription }
            loading = false
        }
    }
}

struct ServerAlbum: View {
    @EnvironmentObject var p: Player
    let account: Account
    let collection: ServerCollection
    @State private var songs: [Song] = []
    @State private var issue: String?
    var body: some View {
        List {
            if let issue { Text(issue) }
            else if songs.isEmpty { ProgressView() }
            else {
                Button("Play all") { p.play(songs) }
                Button("Save as local playlist") {
                    p.library.remember(songs)
                    p.library.lists.append(Playlist(name:collection.title,songs:songs.map(\.id)))
                    p.save()
                }
                Tracks(songs:songs)
            }
        }.navigationTitle(collection.title)
        .task {
            do {
                songs = try await account.open(collection)
                if songs.isEmpty { issue = "Empty collection." }
            } catch { issue = error.localizedDescription }
        }
    }
}

struct SettingsView: View {
    @AppStorage("font") var font = "Figtree"
    @AppStorage("theme") var theme = "System"
    @AppStorage("accent") var accent = "Wave"
    @AppStorage("navigationGlass") var navigationGlass = true
    @AppStorage("glass") var glass = true
    @AppStorage("reactions") var reactions = true
    @AppStorage("playerLyrics") var playerLyrics = false
    @AppStorage("lockLyrics") var lockLyrics = false
    @AppStorage("stage") var stage = "Cover"
    @AppStorage("awake") var awake = false
    @AppStorage("keepLiked") var keepLiked = false
    @AppStorage("wifiOnly") var wifiOnly = true
    @AppStorage("living") var living = true
    @AppStorage("lyricsSize") var size = 23.0
    @AppStorage("offset") var offset = 0.0
    @AppStorage("latin") var latin = false
    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme",selection:$theme) { ForEach(["System","Light","Dark","Black","Cream","Mist"],id:\.self) { Text($0) } }
                Picker("Font",selection:$font) {
                    ForEach(waveFonts,id:\.self) { Text($0) }
                }
                Picker("Accent colour",selection:$accent) {
                    ForEach(palette.keys.sorted(),id:\.self) { Text($0).foregroundColor(Color(hex:palette[$0] ?? 0)) }
                }
                Picker("Player",selection:$stage) {
                    ForEach(["Cover","Vinyl","Orbit"],id:\.self) { Text($0) }
                }
                Toggle("Frosted glass",isOn:$glass)
                Toggle("Navigation glass",isOn:$navigationGlass)
                Toggle("Animated reactions",isOn:$reactions)
                Toggle("Animate artwork",isOn:$living)
            }
            Section("Lyrics") {
                Stepper("Size \(Int(size))",value:$size,in:14...40)
                Stepper("Timing \(offset, specifier:"%.1f") s",value:$offset,in:-10...10,step:0.1)
                Toggle("Show lyrics in Player",isOn:$playerLyrics)
                Toggle("Show lyrics in media controls",isOn:$lockLyrics)
                Toggle("Keep screen on while reading",isOn:$awake)
                Toggle("Latin letters",isOn:$latin)
            }
            Section("Music") {
                Toggle("Download only on Wi-Fi",isOn:$wifiOnly)
                Toggle("Download liked songs when permitted",isOn:$keepLiked)
                NavigationLink("Studio and sleep timer") { Studio() }
                NavigationLink("YouTube Data API") { YouTubeSettings() }
                NavigationLink("Your music server") { ServerView() }
                NavigationLink("Downloads") { Downloads() }
                NavigationLink("In numbers") { Numbers() }
                Button("Clear artwork cache") {
                    Covers.memory.removeAllObjects()
                    try? FileManager.default.removeItem(at:Covers.folder)
                }
            }
            NavigationLink("Backup and restore") { Backups() }
            NavigationLink("About 1-Wave") { About() }
        }.scrollContentBackground(.hidden).background(Ground())
    }
}

struct Studio: View {
    @EnvironmentObject var p: Player
    let music = Music()
    let bands = ["31","62","125","250","500","1k","2k","4k","8k","16k"]
    var body: some View {
        Form {
            Section("Playback") {
                Text("Speed · \(p.library.rate,specifier:"%.2f")×")
                Slider(value:$p.library.rate,in:0.5...2,step:0.05) { done in if !done { p.applySound() } }
                Menu("Sleep timer") {
                    ForEach([5,10,15,30,45,60,90],id:\.self) { minutes in
                        Button("\(minutes) minutes") { p.sleep = Date().addingTimeInterval(Double(minutes*60)) }
                    }
                    Button("Off") { p.sleep = nil }
                }
                if let sleep = p.sleep { Text(sleep,style:.timer) }
                if p.duration > 0 {
                    Button("Set loop start") { p.abStart = p.library.position; p.abEnd = nil }
                    if let start = p.abStart {
                        Button("Set loop end") { p.abEnd = p.library.position }.disabled(p.library.position < start+1)
                        Button("Clear loop") { p.abStart = nil; p.abEnd = nil }
                    }
                }
            }
            Section("Files and downloads") {
                Toggle("Bypass effects for lossless files",isOn:$p.library.studio.bypassLossless)
                    .onChange(of:p.library.studio.bypassLossless) { _ in p.applySound() }
                Text("Balance · \(Int(p.library.studio.balance*100))")
                Slider(value:$p.library.studio.balance,in:-1...1,step:0.05) { editing in if !editing { p.applySound() } }
                Text("Crossfade · \(Int(p.library.fade)) s")
                Slider(value:$p.library.fade,in:0...12,step:1) { done in if !done { p.applySound() } }
                Text("Pitch · \(Int(p.library.pitch)) cents")
                Slider(value:$p.library.pitch,in:-1200...1200,step:50) { done in if !done { p.applySound() } }
                Text("Room · \(Int(p.library.reverb))%")
                Slider(value:$p.library.reverb,in:0...80) { done in if !done { p.applySound() } }
            }
            Section("Equaliser · Files and downloads") {
                NavigationLink("Parametric equaliser") { Parametric() }
                Menu("Presets") {
                    ForEach(music.presets(),id:\.self) { name in
                        Button(name) {
                            p.library.studio.frequency = StudioOptions().frequency
                            p.library.studio.bandwidth = StudioOptions().bandwidth
                            p.library.eq = bands.indices.map { music.gain(preset:name,band:Int32($0)) }
                            p.applySound()
                        }
                    }
                }
                ForEach(bands.indices,id:\.self) { i in
                    HStack {
                        Text("\(Int(p.library.studio.frequency[i]))").font(.caption).frame(width:45)
                        Slider(value:$p.library.eq[i],in:-12...12,step:0.5) { done in if !done { p.applySound() } }
                        Text("\(p.library.eq[i],specifier:"%.1f")").font(.caption.monospacedDigit())
                    }
                }
                Button("Reset sound") {
                    p.library.custom = nil
                    p.library.eq = Array(repeating:0,count:10)
                    p.library.rate = 1
                    p.library.reverb = 0
                    p.library.pitch = 0
                    p.library.fade = 0
                    p.applySound()
                }
            }
        }.navigationTitle("Studio")
    }
}

struct Parametric: View {
    @EnvironmentObject var p: Player
    var body: some View {
        Form {
            ForEach(0..<10,id:\.self) { i in
                Section("Band \(i+1)") {
                    Text("Frequency · \(Int(p.library.studio.frequency[i])) Hz")
                    Slider(value:Binding(
                        get:{ log2(p.library.studio.frequency[i]) },
                        set:{ p.library.studio.frequency[i] = min(20000,max(20,exp2($0))) }
                    ),in:log2(Float(20))...log2(Float(20000))) { editing in if !editing { p.applySound() } }
                    Text("Width · \(p.library.studio.bandwidth[i],specifier:"%.1f") octaves")
                    Slider(value:$p.library.studio.bandwidth[i],in:0.1...5,step:0.1) { editing in if !editing { p.applySound() } }
                    Text("Gain · \(p.library.eq[i],specifier:"%.1f") dB")
                    Slider(value:$p.library.eq[i],in:-12...12,step:0.5) { editing in if !editing { p.applySound() } }
                }
            }
        }.navigationTitle("Parametric EQ")
    }
}

struct LibraryBackup: Codable {
    let custom: StudioOptions?
    let format: String
    let favorites: Transfer
    let history: Transfer
    let playlists: [Transfer]
    let eq: [Float]
    let rate: Float
    let pitch: Float
    let room: Float
    let fade: Double

    init(_ library: Library) {
        custom = library.custom
        format = "1-wave/ios-library/1"
        favorites = Transfer(Playlist(name:"Liked",songs:library.favorites),library:library)
        history = Transfer(Playlist(name:"History",songs:library.history),library:library)
        playlists = library.lists.map { Transfer($0,library:library) }
        eq = library.eq
        rate = library.rate
        pitch = library.pitch
        room = library.reverb
        fade = library.fade
    }

    func restore(into library: inout Library) throws -> Int {
        guard custom?.valid != false, format == "1-wave/ios-library/1", eq.count == 10, eq.allSatisfy({ (-12...12).contains($0) }),
              (0.5...2).contains(rate), (-1200...1200).contains(pitch), (0...80).contains(room), (0...12).contains(fade),
              playlists.count <= 500 else { throw Failure("Invalid library backup.") }
        var missed = 0
        let index = Transfer.index(library)
        func ids(_ transfer: Transfer) -> [String] {
            let result = (try? transfer.match(using:index))?.songs ?? []
            missed += transfer.songs.count - result.count
            return result
        }
        for transfer in playlists {
            let songs = ids(transfer)
            guard songs.count > 0 || transfer.songs.isEmpty else { continue }
            if !library.lists.contains(where:{ $0.name == transfer.name && $0.songs == songs }) {
                library.lists.append(Playlist(name:transfer.name,songs:songs))
            }
        }
        var liked = Set(library.favorites)
        library.favorites += ids(favorites).filter { liked.insert($0).inserted }
        var played = Set(library.history)
        library.history += ids(history).filter { played.insert($0).inserted }
        library.custom = custom
        library.eq = eq
        library.rate = rate
        library.pitch = pitch
        library.reverb = room
        library.fade = fade
        return missed
    }
}

struct Backups: View {
    @EnvironmentObject var p: Player
    @State private var document: PlaylistDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var message = ""
    var body: some View {
        Form {
            Section {
                Button("Save a backup") {
                    let library = p.library
                    Task {
                        do {
                            let data = try await Task.detached { try JSONEncoder().encode(LibraryBackup(library)) }.value
                            document = PlaylistDocument(data:data)
                            exporting = true
                        } catch { p.error = error.localizedDescription }
                    }
                }
                Button("Restore a backup") { importing = true }
            } footer: {
                Text("Back up playlists, liked songs, recent history and sound settings. Import music before restoring. Restore merges exact title and artist matches and replaces sound settings.")
            }
            if !message.isEmpty { Text(message) }
        }
        .navigationTitle("Backup")
        .fileExporter(isPresented:$exporting,document:document,contentType:.json,defaultFilename:"1-Wave Library") { result in
            if case let .failure(error) = result { p.error = error.localizedDescription }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
            Task {
                do {
                    let file = try result.get()
                    let scoped = file.startAccessingSecurityScopedResource()
                    defer { if scoped { file.stopAccessingSecurityScopedResource() } }
                    let backup = try await Task.detached {
                        try JSONDecoder().decode(LibraryBackup.self,from:Files.read(file,limit:32_000_000))
                    }.value
                    var library = p.library
                    let missed = try backup.restore(into:&library)
                    p.library = library
                    p.applySound()
                    message = "Restored. \(missed) unmatched entries skipped."
                } catch { p.error = error.localizedDescription }
            }
        }
    }
}

struct About: View {
    var body: some View {
        ScrollView {
            VStack(spacing:24) {
                Image("Badge").resizable().frame(width:120,height:120).shadow(color:.purple.opacity(0.45),radius:22)
                Text("1-wave").font(.largeTitle.weight(.heavy))
                Text("Unofficial community iOS port").font(.headline)
                Text("Based on 1-wave 2.0.27\nDesigned and developed by Aakash Sharma").multilineTextAlignment(.center)
                Link("Original project",destination:URL(string:"https://github.com/xskysharma/1-wave")!)
                Link("iOS source code",destination:URL(string:"https://github.com/ma7a1213/1-wave-ios")!)
                NavigationLink("Licences") {
                    ScrollView {
                        Text((try? String(contentsOf:Bundle.main.bundleURL.appendingPathComponent("LICENCES.txt"),encoding:.utf8)) ?? "See the component notices in the source.")
                            .font(.caption).padding()
                    }.navigationTitle("Licences")
                }
                Link("Check for updates",destination:URL(string:"https://github.com/ma7a1213/1-wave-ios/releases")!)
                Link("GPL-3.0",destination:URL(string:"https://github.com/ma7a1213/1-wave-ios/blob/main/LICENSE")!)
            }.padding(28).raised().padding()
        }.navigationTitle("About").background(Ground())
    }
}
