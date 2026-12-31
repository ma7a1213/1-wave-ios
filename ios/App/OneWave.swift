import SwiftUI
import AVKit
import WaveCore

@main
struct OneWaveApp: App {
    @StateObject private var player = Player()
    @Environment(\.scenePhase) private var scene
    @AppStorage("theme") var theme = "System"
    @AppStorage("accent") var accent = "Wave"
    @State private var full = false

    var body: some Scene {
        WindowGroup {
            Group {
                if player.ready {
                    TabView {
                        page("Home", "house.fill") { Home() }
                        page("Search", "magnifyingglass") { Discover() }
                        page("Library", "square.stack.fill") { CollectionView() }
                        page("Radio", "radio.fill") { Stations() }
                        page("Settings", "gearshape.fill") { SettingsView() }
                    }
                    .fullScreenCover(isPresented:$full) { NowPlaying() }
                } else { ProgressView("Opening 1-Wave") }
            }
            .environmentObject(player)
            .tint(Color(hex:palette[accent] ?? 0xD12A82))
            .preferredColorScheme(theme == "System" ? nil : theme == "Dark" ? .dark : .light)
            .task { await player.start() }
            .onChange(of:scene) { if $0 != .active { player.save() } }
            .alert("1-Wave", isPresented:Binding(get:{ player.error != nil && !full },set:{ if !$0 { player.error = nil } })) {
                Button("OK") { player.error = nil }
            } message: { Text(player.error ?? "") }
        }
    }

    func page<Content:View>(_ name: String, _ symbol: String, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            content().navigationTitle(name)
                .safeAreaInset(edge:.bottom) {
                    if let song = player.library.current {
                        HStack {
                            Button { full = true } label: {
                                HStack {
                                    Art(song:song, size:44)
                                    Caption(song:song)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            PlayButton()
                            Button { player.advance() } label: { Image(systemName:"forward.fill").frame(width:44,height:44) }
                                .accessibilityLabel("Next track")
                        }
                        .padding(9).background(.ultraThinMaterial, in:RoundedRectangle(cornerRadius:21))
                        .shadow(color:.black.opacity(0.12), radius:12, y:4).padding(.horizontal,12).padding(.bottom,6)
                    }
                }
        }.tabItem { Label(name,systemImage:symbol) }
    }
}

let palette = ["Wave":0xD12A82,"Cherry":0xC8102E,"Mustard":0xE5A912,"Tangerine":0xF26A1B,
               "Royal":0x2B47D9,"Amethyst":0x7430D6,"Emerald":0x0B7F55,"Peacock":0x0A7C86,
               "Azure":0x0B79D0,"Orchid":0xD0328C,"Copper":0xB4664E]
extension Color {
    init(hex: Int) {
        self.init(red:Double(hex >> 16)/255,green:Double(hex >> 8 & 255)/255,blue:Double(hex & 255)/255)
    }
}

struct Ground: View {
    @AppStorage("theme") var theme = "System"
    var body: some View {
        ZStack {
            switch theme {
            case "Cream": Color(hex:0xF4ECDC)
            case "Mist": Color(hex:0xE4ECF7)
            default: Color(uiColor:.systemGroupedBackground)
            }
            LinearGradient(colors:[Color.accentColor.opacity(0.17),.clear,.purple.opacity(0.09)], startPoint:.topLeading,endPoint:.bottomTrailing)
        }.ignoresSafeArea()
    }
}

struct Art: View {
    @EnvironmentObject var p: Player
    let song: Song
    let size: CGFloat
    @State private var cover: UIImage?
    var body: some View {
        ZStack {
            LinearGradient(colors:[.purple,.pink,Color(hex:0x36124C)],startPoint:.topLeading,endPoint:.bottomTrailing)
            if let cover { Image(uiImage:cover).resizable().scaledToFill() }
            else { Image(systemName:song.source == .radio ? "radio.fill" : "waveform").font(.system(size:size*0.4)).foregroundStyle(.white) }
        }
        .frame(width:size,height:size).clipShape(RoundedRectangle(cornerRadius:size*0.16, style:.continuous))
        .task(id:song.id) {
            cover = nil
            let image = await Covers.image(song, account:p.account)
            if !Task.isCancelled { cover = image }
        }.accessibilityHidden(true)
    }
}

struct Caption: View {
    let song: Song
    var body: some View {
        VStack(alignment:.leading, spacing:3) {
            Text(song.title).font(.headline)
            Text(song.artist).font(.subheadline).foregroundStyle(.secondary)
        }.lineLimit(1).frame(maxWidth:.infinity, alignment:.leading)
    }
}

struct PlayButton: View {
    @EnvironmentObject var p: Player
    var body: some View {
        Button { p.toggle() } label: {
            Image(systemName:p.playing ? "pause.fill" : "play.fill").frame(width:44,height:44)
                .foregroundStyle(.white).background(LinearGradient(colors:[.pink,.purple],startPoint:.topLeading,endPoint:.bottomTrailing),in:Circle())
                .overlay { if p.buffering { ProgressView().tint(.white) } }
        }.accessibilityLabel(p.playing ? "Pause" : "Play")
    }
}

struct TrackActions: View {
    @EnvironmentObject var p: Player
    let song: Song
    var body: some View {
        Button { p.favorite(song) } label: { Label(p.library.favorites.contains(song.id) ? "Remove from favorites" : "Favorite",systemImage:"heart") }
        Button { p.enqueue(song,next:true) } label: { Label("Play next", systemImage:"text.insert") }
        Button { p.enqueue(song,next:false) } label: { Label("Add to queue",systemImage:"text.append") }
        Menu("Add to playlist") {
            Button("New playlist from song") {
                p.library.remember([song])
                p.library.lists.append(Playlist(name:song.title,songs:[song.id]))
                p.save()
            }
            ForEach(p.library.lists) { list in Button(list.name) { p.add(song,to:list.id) } }
        }
        if p.progress[song.id] != nil { Button("Cancel download") { p.finish(song.id) } }
        else if song.canSave && p.local(song) == nil {
            Button(p.failed.contains(song.id) ? "Retry download" : "Download") { p.download(song) }
        }
        if let page = song.page { Link(song.licence ?? "Source",destination:page) }
    }
}

struct Tracks: View {
    @EnvironmentObject var p: Player
    let songs: [Song]
    var body: some View {
        ForEach(songs.indices,id:\.self) { i in
            let song = songs[i]
            HStack {
                Button { p.play(songs,at:i) } label: {
                    HStack(spacing:12) {
                        Art(song:song,size:48)
                        Caption(song:song)
                        if p.library.current?.id == song.id { Image(systemName:"waveform").foregroundStyle(.tint) }
                        if p.local(song) != nil { Image(systemName:"arrow.down.circle.fill").foregroundStyle(.secondary) }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                if let progress = p.progress[song.id] { ProgressView(value:progress).frame(width:32) }
                Menu { TrackActions(song:song) } label: { Image(systemName:"ellipsis").frame(width:36,height:44) }
                    .accessibilityLabel("Options for \(song.title)")
            }.contextMenu { TrackActions(song:song) }
        }
    }
}
