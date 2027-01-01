import SwiftUI
import WebKit
import SafariServices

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

struct TrackPlayback: View {
    @EnvironmentObject private var p: Player
    let item: Listing
    let matches: [Song]
    let checkingServer: Bool
    @State private var source = 0
    @State private var video: YouTube.Result?
    @State private var searching = false
    @State private var badLink = false
    private var target: Song { matches.first ?? item.musicRequest }

    var body: some View {
        VStack(spacing:12) {
            Picker("Playback source",selection:$source) {
                Text("Full song").tag(0)
                Text("YouTube").tag(1)
                Text("Preview").tag(2)
            }.pickerStyle(.segmented)
            if source == 0 {
                if let current = p.library.current, item.matches(current) {
                    Transport().id(current.id)
                    HStack {
                        Heart(song:current)
                        Text(p.buffering ? "Connecting…" : current.quality).font(.caption).foregroundStyle(.secondary)
                        Menu { TrackActions(song:current) } label: {
                            Image(systemName:"ellipsis.circle").frame(width:44,height:44)
                        }.accessibilityLabel("Track options")
                    }
                } else if checkingServer && matches.isEmpty {
                    ProgressView("Checking your server…")
                } else {
                    HStack(spacing:22) {
                        Heart(song:target)
                        Button { p.play([target]) } label: {
                            Label("Play",systemImage:"play.fill").font(.headline)
                                .frame(minWidth:112,minHeight:32)
                        }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).accessibilityIdentifier("track-play")
                        Menu { TrackActions(song:target) } label: {
                            Image(systemName:"ellipsis.circle").font(.title2).frame(width:44,height:44)
                        }.accessibilityLabel("Track options")
                    }
                }
                if matches.isEmpty {
                    Text("Uses your Music library or Apple Music subscription.").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text(target.source == .server ? "Your music server" : "Your library").font(.footnote).foregroundStyle(.secondary)
                }
            } else if source == 1 {
                if let video {
                    VideoPanel(result:video).id(video.id)
                } else {
                    Text("Paste a YouTube or YouTube Music link to play it here.").font(.footnote)
                }
                PasteButton(payloadType:String.self) { links in
                    if let link = links.first, let result = YouTube.sharedMedia(link.trimmingCharacters(in:.whitespacesAndNewlines)) {
                        if p.playing || p.buffering { p.pause() }
                        video = result
                        badLink = false
                    } else { badLink = true }
                }
                if badLink { Text("Paste a video or playlist URL.").font(.footnote) }
                Button { searching = true } label: {
                    Label("Find on YouTube",systemImage:"magnifyingglass")
                }
            } else {
                DeezerWidget(number:item.number).frame(height:170).clipShape(RoundedRectangle(cornerRadius:12))
                Text("Deezer controls preview length and availability.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.borderless)
        .sheet(isPresented:$searching) {
            NavigationStack {
                Discover(scope:"YouTube",query:item.title + " " + item.artist)
                    .toolbar { Button("Done") { searching = false } }
            }
        }
        .onChange(of:source) { value in if value != 0 && (p.playing || p.buffering) { p.pause() } }
        .onChange(of:p.playing) { if $0 { source = 0 } }
    }
}

// Let Deezer present and operate its own widget. No raw preview URLs.
private struct DeezerWidget: UIViewRepresentable {
    let number: String
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = .all
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame:.zero,configuration:config)
        if UInt64(number) != nil, let url = secure("https://widget.deezer.com/widget/dark/track/" + number) {
            view.load(URLRequest(url:url))
        }
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: ()) {
        view.pauseAllMediaPlayback()
        view.stopLoading()
    }
}

struct CatalogDetail: View {
    @EnvironmentObject private var p: Player
    let item: Listing
    @State private var refresh = 0
    @State private var checkingServer = true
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
                if item.kind == "track" {
                    TrackPlayback(item:item,matches:matches,checkingServer:checkingServer)
                } else {
                    Link("Open in Deezer",destination:item.link).buttonStyle(.borderedProminent)
                    YouTubeSites(query:item.title + " " + (item.kind == "artist" ? "" : item.artist))
                }
            }.frame(maxWidth:.infinity).multilineTextAlignment(.center).listRowBackground(Color.clear)
            if item.kind == "track" {
                if !matches.isEmpty { Section("Play from your library") { Tracks(songs:matches) } }
                if let issue { Text(issue) }
                Link("Open in Deezer",destination:item.link)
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
            checkingServer = true
            defer { checkingServer = false }
            let same: (Song) -> Bool = { song in
                guard song.source != .music, item.matches(song) else { return false }
                return (try? p.url(song)) != nil
            }
            matches = p.library.tracks.values.filter(same).sorted { p.local($0) != nil && p.local($1) == nil }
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

// Use the system's in-app browser for provider-hosted search and account flows.
// 1-Wave receives neither cookies nor page contents from this browser.
struct YouTubeSite: View {
    let label: String
    let url: URL
    @EnvironmentObject private var player: Player
    @State private var open = false

    var body: some View {
        Button {
            if player.playing || player.buffering { player.pause() }
            open = true
        } label: { Label(label,systemImage:"play.rectangle") }
        .buttonStyle(.borderless)
        .fullScreenCover(isPresented:$open) {
            ProviderBrowser(url:url,open:$open).ignoresSafeArea()
        }
    }
}

private struct ProviderBrowser: UIViewControllerRepresentable {
    let url: URL
    @Binding var open: Bool

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let presentation: Binding<Bool>
        init(_ presentation: Binding<Bool>) { self.presentation = presentation }
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
            presentation.wrappedValue = false
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($open) }
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url:url)
        controller.delegate = context.coordinator
        controller.dismissButtonStyle = .done
        return controller
    }
    func updateUIViewController(_ controller: SFSafariViewController,context: Context) {}
}

struct YouTubeSites: View {
    let query: String
    var body: some View {
        if let music = YouTube.site(query,music:true), let videos = YouTube.site(query,music:false) {
            YouTubeSite(label:query.isEmpty ? "Browse YouTube Music" : "Search YouTube Music",url:music)
                .accessibilityIdentifier("youtube-music-search")
            YouTubeSite(label:query.isEmpty ? "Browse YouTube" : "Search YouTube videos",url:videos)
                .accessibilityIdentifier("youtube-video-search")
        }
    }
}

enum EmbedStatus: Equatable {
    case loading, ready, playing, paused, ended, failed(String)
    static func failure(_ code: Int) -> EmbedStatus {
        switch code {
        case 100: return .failed("This video is private or unavailable.")
        case 101, 150: return .failed("YouTube couldn’t play this here. Tap Watch on YouTube below and sign in on the official page if asked.")
        case 153: return .failed("YouTube couldn’t verify the player identity. Try the official page.")
        default: return .failed("YouTube couldn’t load this video. Try again or use the official page.")
        }
    }
}

// Only the documented YouTube IFrame API controls the visible player. The bundle
// origin is derived at run time so a legitimately re-signed app uses its actual ID.
struct VideoCommand {
    let id = UUID()
    var operation = ""
}

struct YouTubePlayer: UIViewRepresentable {
    let media: YouTube.Result
    @Binding var status: EmbedStatus
    var active: Bool
    @Binding var position: Double
    @Binding var duration: Double
    var command: VideoCommand

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var state: Binding<EmbedStatus>
        var active = true
        let position: Binding<Double>
        let duration: Binding<Double>
        var last: UUID
        init(_ panel: YouTubePlayer) {
            state = panel.$status
            position = panel.$position
            duration = panel.$duration
            last = panel.command.id
        }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let value = message.body as? String else { return }
            if value.hasPrefix("time:") {
                let parts = value.split(separator:":")
                guard parts.count == 3, let t = Double(parts[1]), let end = Double(parts[2]),
                      (0...604800).contains(t), (0...604800).contains(end) else { return }
                if duration.wrappedValue != end { duration.wrappedValue = end }
                if position.wrappedValue != t { position.wrappedValue = t }
                return
            }
            switch value {
            case "ready": state.wrappedValue = .ready
            case "1": state.wrappedValue = .playing
            case "2": state.wrappedValue = .paused
            case "0": state.wrappedValue = .ended
            default:
                if value.hasPrefix("error:") {
                    state.wrappedValue = .failure(Int(value.dropFirst(6)) ?? -1)
                }
            }
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { state.wrappedValue = .failure(-1) }
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { state.wrappedValue = .failure(-1) }
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { state.wrappedValue = .failure(-1) }
    }

    static func document(_ media: YouTube.Result, bundle: String) -> (String,URL)? {
        let name = bundle.lowercased()
        guard name.range(of:"^[a-z0-9.-]+$",options:.regularExpression) != nil,
              let base = secure("https://" + name + "/"),
              media.id.range(of:"^[a-zA-Z0-9_-]{1,200}$",options:.regularExpression) != nil else { return nil }
        let playlist = media.page.path == "/playlist"
        let path = playlist ? "videoseries" : media.id
        var params = ["playsinline":"1","enablejsapi":"1","origin":"https://" + name,"controls":"1"]
        if playlist { params["list"] = media.id }
        guard let url = try? endpoint("https://www.youtube-nocookie.com/embed/" + path,params) else { return nil }
        let src = url.absoluteString.replacingOccurrences(of:"&",with:"&amp;")
        let html = """
        <!doctype html><html><head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body,iframe{margin:0;border:0;width:100%;height:100%;background:black;display:block}</style>
        </head><body>
        <iframe id="video" title="YouTube" src="\(src)" allow="encrypted-media; fullscreen; picture-in-picture" allowfullscreen></iframe>
        <script>
        function report(value) { window.webkit.messageHandlers.youtube.postMessage(String(value)); }
        function onYouTubeIframeAPIReady() {
          window.player = new YT.Player('video', {events:{
            onReady:function(e){
              report('ready');
              setInterval(function(){
                if (!document.hidden) report('time:'+e.target.getCurrentTime()+':'+e.target.getDuration());
              },500);
            },
            onStateChange:function(e){report(e.data)},
            onError:function(e){report('error:'+e.data)}
          }});
        }
        </script>
        <script src="https://www.youtube.com/iframe_api" onerror="report('error:-1')"></script>
        </body></html>
        """
        return (html,base)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(context.coordinator,name:"youtube")
        let view = WKWebView(frame:.zero,configuration:configuration)
        view.navigationDelegate = context.coordinator
        view.scrollView.isScrollEnabled = false
        view.accessibilityIdentifier = "official-player"
        if let bundle = Bundle.main.bundleIdentifier, let (html,base) = Self.document(media,bundle:bundle) {
            view.loadHTMLString(html,baseURL:base)
        } else {
            DispatchQueue.main.async { context.coordinator.state.wrappedValue = .failure(153) }
        }
        return view
    }
    func updateUIView(_ view: WKWebView,context: Context) {
        if command.id != context.coordinator.last {
            context.coordinator.last = command.id
            if active && !command.operation.isEmpty {
                view.evaluateJavaScript("if (window.player) { window.player." + command.operation + "; }",completionHandler:nil)
            }
        }
        if active != context.coordinator.active {
            context.coordinator.active = active
            if !active { view.pauseAllMediaPlayback() }
        }
    }
    static func dismantleUIView(_ view: WKWebView,coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName:"youtube")
        view.navigationDelegate = nil
        view.pauseAllMediaPlayback()
        view.stopLoading()
    }
}

struct VideoPanel: View {
    let result: YouTube.Result
    @Environment(\.scenePhase) private var phase
    @State private var status: EmbedStatus = .loading
    @State private var revision = 0
    @State private var timedOut = false
    @State private var position = 0.0
    @State private var duration = 0.0
    @State private var draft: Double?
    @State private var command = VideoCommand()
    private var playlist: Bool { result.page.path == "/playlist" }
    var body: some View {
        VStack(spacing:12) {
            Color.black.aspectRatio(16.0/9.0,contentMode:.fit).frame(minHeight:200)
                .overlay {
                    YouTubePlayer(media:result,status:$status,active:phase == .active,
                                  position:$position,duration:$duration,command:command).id(revision)
                }
            switch status {
            case .loading:
                if timedOut { retry("The player is taking longer than expected.") }
                else { ProgressView("Loading YouTube…") }
            case .failed(let message): retry(message)
            default:
                if duration > 0 {
                    Slider(value:Binding(get:{ min(duration,draft ?? position) },set:{ draft = $0 }),in:0...duration,onEditingChanged:{ editing in
                        if !editing, let draft { seek(draft); self.draft = nil }
                    }).accessibilityLabel("YouTube playback position")
                    HStack {
                        Text(clock(draft ?? position))
                        Spacer()
                        Text(clock(duration))
                    }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                HStack(spacing:22) {
                    if playlist {
                        Button { send("previousVideo()") } label: { Image(systemName:"backward.end.fill") }.accessibilityLabel("Previous video")
                    }
                    Button { seek(position-10) } label: { Image(systemName:"gobackward.10") }.disabled(duration == 0)
                    Button { send(status == .playing ? "pauseVideo()" : "playVideo()") } label: {
                        Image(systemName:status == .playing ? "pause.circle.fill" : "play.circle.fill").font(.system(size:54))
                    }.accessibilityLabel(status == .playing ? "Pause YouTube" : "Play YouTube")
                    Button { seek(position+10) } label: { Image(systemName:"goforward.10") }.disabled(duration == 0)
                    if playlist {
                        Button { send("nextVideo()") } label: { Image(systemName:"forward.end.fill") }.accessibilityLabel("Next video")
                    }
                }.font(.title2).buttonStyle(.borderless)
                if status == .ready { Text("Tap Play or the video to start.").accessibilityIdentifier("yt-ready") }
                if status == .playing { Text("Playing on YouTube").accessibilityIdentifier("yt-playing") }
                if status == .paused { Text("Paused") }
                if status == .ended { Text("Playback ended") }
            }
        }.task(id:revision) {
            do { try await Task.sleep(nanoseconds:18_000_000_000) } catch { return }
            timedOut = true
        }
    }
    private func send(_ operation: String) { command = VideoCommand(operation:operation) }
    private func seek(_ value: Double) {
        guard value.isFinite else { return }
        send("seekTo(\(min(duration,max(0,value))),true)")
    }
    private func clock(_ value: Double) -> String {
        String(format:"%d:%02d",Int(value)/60,Int(value)%60)
    }
    @ViewBuilder private func retry(_ message: String) -> some View {
        Text(message).multilineTextAlignment(.center).padding(.horizontal)
        Button("Try again") { timedOut = false; status = .loading; duration = 0; position = 0; revision += 1 }
        if let url = secure(result.page.absoluteString.replacingOccurrences(of:"https://music.youtube.com/",with:"https://m.youtube.com/")) {
            YouTubeSite(label:"Watch on YouTube",url:url)
        }
    }
}

struct YouTubeWatch: View {
    let result: YouTube.Result
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:16) {
                    VideoPanel(result:result)
                    Text(result.title).font(.headline).multilineTextAlignment(.center)
                    if !result.author.isEmpty { Text(result.author).foregroundStyle(.secondary) }
                    YouTubeSite(label:"YouTube Music",url:result.page)
                }.padding(.bottom,24)
            }
            .navigationTitle("YouTube").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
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
    @State private var retry = 0
    @State private var connected = YouTube.key() != nil

    var body: some View {
        Section("YouTube") {
            if let media = YouTube.sharedMedia(query) {
                Button { play(media) } label: {
                    Label("Play " + media.title,systemImage:"play.rectangle.fill")
                }.accessibilityIdentifier("youtube-shared-play")
                YouTubeSite(label:"View on YouTube Music",url:media.page)
            } else {
                YouTubeSites(query:query)
                if !connected {
                    Text("Choose a result on the official site to play it here. If YouTube Music asks for its app, use YouTube videos instead.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                NavigationLink(connected ? "YouTube settings" : "Enable native results with an API key") { YouTubeSettings() }
                if connected && !query.isEmpty {
                    Picker("Type",selection:$kind) {
                        Text("Songs and videos").tag("video")
                        Text("Artists").tag("channel")
                        Text("Playlists").tag("playlist")
                    }.onChange(of:kind) { _ in token = nil }
                }
                ForEach(items) { result in
                    if result.page.path.hasPrefix("/channel/") {
                        YouTubeSite(label:result.title,url:result.page)
                    } else {
                        Button { play(result) } label: {
                            HStack {
                                AsyncImage(url:result.image) { image in image.resizable().scaledToFill() }
                                    placeholder: { Color.secondary.opacity(0.1) }
                                    .frame(width:84,height:52).clipped()
                                VStack(alignment:.leading) {
                                    Text(result.title).lineLimit(2)
                                    Text(result.author).font(.caption)
                                }
                                Spacer()
                                Image(systemName:"play.circle")
                            }
                        }.accessibilityIdentifier("youtube-result-" + result.id)
                    }
                }
                if busy { ProgressView() }
                if let issue {
                    Text(issue).font(.footnote)
                    Button("Try again") { retry += 1 }
                } else if let next, !busy { Button("Show more") { token = next } }
            }
        }
        .sheet(item:$selected) { result in YouTubeWatch(result:result) }
        .task(id:[kind,token ?? "",query,String(retry)]) {
            if token == nil { items = []; next = nil }
            issue = nil
            guard YouTube.sharedMedia(query) == nil else { return }
            guard let key = YouTube.key() else {
                connected = false; busy = false; items = []; next = nil; token = nil
                return
            }
            connected = true
            busy = true
            do {
                let (found,cursor) = try await YouTube.search(query,type:kind,token:token,key:key)
                try Task.checkCancellation()
                var seen = Set(items.map(\.id))
                items += found.filter { seen.insert($0.id).inserted }
                next = cursor
                if items.isEmpty && cursor == nil { issue = "No results available for this search. Try the official site above." }
            } catch { if !Task.isCancelled { issue = error.localizedDescription } }
            if !Task.isCancelled { busy = false }
        }
    }
    private func play(_ result: YouTube.Result) {
        if player.playing || player.buffering { player.pause() }
        selected = result
    }
}
