import SwiftUI
import UniformTypeIdentifiers
import AVKit
import MediaPlayer
import Translation
import WaveCore

struct Heart: View {
    @AppStorage("reactions") var reactions = true
    @EnvironmentObject var p: Player
    let song: Song
    var body: some View {
        let liked = p.library.favorites.contains(song.id)
        Button { withAnimation(reactions ? .spring() : nil) { p.favorite(song) } } label: {
            Image(systemName:liked ? "heart.fill" : "heart").font(.title2).foregroundColor(liked ? .pink : .primary)
                .scaleEffect(liked ? 1.1 : 1).frame(width:40,height:44)
        }.accessibilityLabel(liked ? "Unlike" : "Like")
    }
}

struct Transport: View {
    @EnvironmentObject var p: Player
    @State private var draft: Double?
    var body: some View {
        VStack(spacing:6) {
            if p.duration > 0 && p.library.current?.source != .radio {
                HStack {
                    Text(clock(draft ?? p.library.position))
                    Spacer()
                    Text("−" + clock(p.duration - (draft ?? p.library.position)))
                }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Slider(value:Binding(get:{ min(p.duration,draft ?? p.library.position) },set:{ draft = $0 }),
                       in:0...max(1,p.duration),onEditingChanged:{ active in
                    if !active, let draft { p.seek(draft); self.draft = nil }
                }).tint(.primary).accessibilityLabel("Playback position")
            }
            HStack {
                Button {
                    p.library.shuffle.toggle()
                    if p.library.shuffle { p.shuffle() }
                    p.save()
                } label: { Image(systemName:"shuffle").foregroundColor(p.library.shuffle ? .pink : .secondary) }
                    .accessibilityLabel("Shuffle")
                Spacer()
                Button { p.previous() } label: { Image(systemName:"backward.end.fill") }.accessibilityLabel("Previous")
                Spacer()
                PlayButton().scaleEffect(1.18)
                Spacer()
                Button { p.advance() } label: { Image(systemName:"forward.end.fill") }.accessibilityLabel("Next")
                Spacer()
                Button {
                    p.library.loop = (p.library.loop + 1) % 3
                    p.preload()
                    p.save()
                } label: { Image(systemName:p.library.loop == 1 ? "repeat.1" : "repeat").foregroundColor(p.library.loop == 0 ? .secondary : .pink) }
                    .accessibilityLabel(["Repeat off","Repeat one","Repeat all"][p.library.loop])
            }.font(.title2).foregroundStyle(.primary).padding(10)
        }
    }

    func clock(_ t: Double) -> String {
        let value = Int(max(0,t))
        return String(format:"%d:%02d",value/60,value%60)
    }
}

struct AudioRoute: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        return view
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct Volume: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView()
        return view
    }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

struct NowPlaying: View {
    @EnvironmentObject var p: Player
    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) var reduce
    @AppStorage("playerLyrics") var playerLyrics = false
    @AppStorage("stage") var stage = "Cover"
    @AppStorage("living") var living = true
    @State private var tab = "Player"
    @State private var studio = false
    @State private var volume = false
    var body: some View {
        NavigationStack {
            if let song = p.library.current {
                GeometryReader { geometry in
                    ZStack {
                        Color.black.ignoresSafeArea()
                        Art(song:song,size:max(geometry.size.width,geometry.size.height))
                            .blur(radius:65).opacity(0.58).allowsHitTesting(false)
                            .frame(width:geometry.size.width,height:geometry.size.height).clipped()
                        LinearGradient(colors:[.clear,.black.opacity(0.84)],startPoint:.top,endPoint:.bottom).ignoresSafeArea()
                        VStack(spacing:12) {
                            HStack {
                                Button { dismiss() } label: { Image(systemName:"chevron.down").frame(width:44,height:44) }
                                    .accessibilityLabel("Close player")
                                Spacer()
                                Button { studio = true } label: { Image(systemName:"slider.horizontal.3").frame(width:44,height:44) }
                                    .accessibilityLabel("Studio")
                            }
                            if tab == "Player" {
                                ScrollView(showsIndicators:false) {
                                    VStack(spacing:20) {
                                        StageArt(song:song,size:min(geometry.size.width*0.84,max(165,geometry.size.height*0.44)),
                                                 stage:stage,animate:living && !reduce && p.playing)
                                            .id(song.id).transition(.opacity)
                                            .scaleEffect(p.playing || reduce || !living ? 1 : 0.91)
                                            .animation(.spring(response:0.52,dampingFraction:0.78),value:p.playing)
                                            .shadow(radius:18)
                                        VStack(alignment:.leading,spacing:10) {
                                            Text(song.title).font(.title.bold()).lineLimit(3)
                                            ScrollView(.horizontal,showsIndicators:false) {
                                                HStack {
                                                    related(song.artist,field:\.artist)
                                                    if !song.album.isEmpty { related(song.album,field:\.album) }
                                                    Text(song.quality).font(.caption.bold())
                                                }
                                            }
                                            if let page = song.page { Link(song.licence ?? "Source",destination:page).font(.caption) }
                                        }.frame(maxWidth:.infinity,alignment:.leading)
                                        HStack(spacing:16) {
                                            Heart(song:song)
                                            if song.canSave && p.local(song) == nil {
                                                Button { p.download(song) } label: { Image(systemName:"arrow.down") }.accessibilityLabel("Download")
                                            }
                                            Button { volume.toggle() } label: { Image(systemName:"speaker.wave.2") }.accessibilityLabel("Volume")
                                            AudioRoute().frame(width:42,height:44)
                                            Menu { TrackActions(song:song) } label: { Image(systemName:"ellipsis") }.accessibilityLabel("Track options")
                                        }.padding(.horizontal,20).background(.ultraThinMaterial,in:Capsule())
                                        if volume { Volume().frame(height:36) }
                                        if playerLyrics, let line = p.line {
                                            Button(line) { tab = "Lyrics" }.font(.headline).lineLimit(2)
                                        }
                                        Transport()
                                    }.padding(.horizontal,6)
                                }
                            } else if tab == "Lyrics" { LyricsView(song:song).id(song.id) }
                            else { UpNext() }
                            Picker("View",selection:$tab) {
                                ForEach(["Player","Lyrics","Up next"],id:\.self) { Text($0) }
                            }.pickerStyle(.segmented).padding(6).background(.thinMaterial,in:Capsule())
                        }.padding(.horizontal,18).padding(.bottom,8)
                    }
                }
                .tint(.white).preferredColorScheme(.dark)
                .sheet(isPresented:$studio) { NavigationStack { Studio() } }
                .alert("Playback",isPresented:Binding(get:{ p.error != nil },set:{ if !$0 { p.error = nil } })) {
                    Button("OK") { p.error = nil }
                } message: { Text(p.error ?? "") }
            }
        }
    }

    func related(_ text: String,field: KeyPath<Song,String>) -> some View {
        NavigationLink {
            SongList(title:text,ids:p.library.tracks.values.filter { $0[keyPath:field] == text }.map(\.id))
        } label: {
            HStack { Text(text); Image(systemName:"chevron.right").font(.caption) }
                .font(.subheadline).padding(10).background(.thinMaterial,in:Capsule())
        }
    }
}

struct UpNext: View {
    @EnvironmentObject var p: Player
    var body: some View {
        List {
            if p.library.queue.isEmpty { Text("Your queue is empty.") }
            ForEach(p.library.queue.indices,id:\.self) { i in
                if let song = p.library.tracks[p.library.queue[i]] {
                    Button { p.select(i) } label: {
                        HStack {
                            Art(song:song,size:42)
                            Caption(song:song)
                            if p.library.index == i { Image(systemName:"waveform") }
                        }
                    }.buttonStyle(.plain)
                }
            }
            .onMove { offsets, to in
                var order = Array(p.library.queue.indices)
                order.move(fromOffsets:offsets,toOffset:to)
                p.library.index = order.firstIndex(of:p.library.index) ?? 0
                p.library.queue.move(fromOffsets:offsets,toOffset:to)
                p.preload()
                p.save()
            }
            .onDelete { offsets in
                let current = p.library.index
                let removed = offsets.contains(current)
                let playing = p.playing
                if removed { p.stop() }
                p.library.queue.remove(atOffsets:offsets)
                p.library.index = max(0,min(current - offsets.filter { $0 < current }.count,p.library.queue.count-1))
                if removed {
                    p.library.position = 0
                    p.duration = 0
                    if playing && p.library.current != nil { p.select() }
                }
                p.preload()
                p.save()
            }
        }.scrollContentBackground(.hidden).navigationTitle("Up next")
            .toolbar { EditButton() }
    }
}

struct StageArt: View {
    let song: Song
    let size: CGFloat
    let stage: String
    let animate: Bool
    var body: some View {
        if stage == "Cover" { Art(song:song,size:size) }
        else {
            TimelineView(.animation(minimumInterval:1.0/30,paused:!animate)) { time in
                let angle = Angle.degrees(time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:18) * 20)
                ZStack {
                    Circle().fill(.black)
                    ForEach(1...12,id:\.self) { i in
                        Circle().stroke(.white.opacity(0.12),lineWidth:0.7).padding(CGFloat(i)*size/58)
                    }
                    Art(song:song,size:size*(stage == "Vinyl" ? 0.56 : 0.85)).clipShape(Circle())
                        .rotationEffect(stage == "Vinyl" ? angle : .zero)
                    if stage == "Vinyl" { Circle().fill(.black).frame(width:16,height:16) }
                    else {
                        Circle().fill(.pink).frame(width:14,height:14).offset(y:-size*0.47).rotationEffect(angle)
                    }
                }.frame(width:size,height:size)
            }
        }
    }
}

struct LyricsView: View {
    @AppStorage("awake") var awake = false
    @EnvironmentObject var p: Player
    let song: Song
    @State private var importing = false
    @State private var finding = false
    @State private var verses: [Verse] = []
    @State private var search = ""
    @AppStorage("lyricsSize") var size = 23.0
    @AppStorage("offset") var offset = 0.0
    @AppStorage("latin") var latin = false
    var body: some View {
        let text = p.library.lyrics[song.id] ?? ""
        let active = verses.lastIndex { Double($0.ms)/1000 <= p.library.position + offset }
        VStack {
            HStack {
                if song.source != .radio && text.isEmpty {
                    Button(finding ? "Searching…" : "Find lyrics") {
                        finding = true
                        Task {
                            defer { finding = false }
                            do {
                                let words = try await Catalog.lyrics(song)
                                if p.library.lyrics[song.id] == nil {
                                    p.library.lyrics[song.id] = words
                                    p.save()
                                }
                            } catch { p.error = error.localizedDescription }
                        }
                    }.disabled(finding)
                }
                Button("Import lyrics") { importing = true }
                if let id = song.serverID, let account = p.account, song.id.hasPrefix(account.identity + ":") {
                    Button("From server") {
                        Task {
                            do {
                                p.library.lyrics[song.id] = try await account.lyrics(id,for:song)
                                p.save()
                            } catch { p.error = error.localizedDescription }
                        }
                    }
                }
            }
            if text.isEmpty { Spacer(); Text("Choose a timed LRC or a plain text file."); Spacer() }
            else {
                TextField("Find a line",text:$search).textFieldStyle(.roundedBorder)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:20) {
                            if verses.isEmpty { LyricLine(text:text,size:size,latin:latin) }
                            ForEach(verses.indices,id:\.self) { i in
                                if search.isEmpty || verses[i].words.localizedCaseInsensitiveContains(search) {
                                    Button { p.seek(Double(verses[i].ms)/1000 - offset) } label: {
                                        LyricLine(text:verses[i].words,size:size,latin:latin)
                                            .opacity(active == i ? 1 : 0.52).multilineTextAlignment(.leading)
                                    }.id(i)
                                }
                            }
                        }
                    }.onChange(of:active) { value in
                        if let value, search.isEmpty { withAnimation { proxy.scrollTo(value,anchor:.center) } }
                    }
                }
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = awake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .task(id:text) { verses = Music().lyrics(text:text) }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.data],allowsMultipleSelection:false) { result in
            Task { await p.receive(result,lyricsFor:song.id) }
        }
    }
}

struct LyricLine: View {
    let text: String
    let size: Double
    let latin: Bool
    @State private var translate = false
    var body: some View {
        let label = Text(latin ? text.applyingTransform(.toLatin,reverse:false) ?? text : text)
            .font(.system(size:size,weight:.bold))
        if #available(iOS 17.4, *) {
            label.translationPresentation(isPresented:$translate,text:text)
                .contextMenu { Button("Translate") { translate = true } }
        } else { label }
    }
}
