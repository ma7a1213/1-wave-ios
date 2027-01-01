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
                YouTubeSites(query:item.title + " " + (item.kind == "artist" ? "" : item.artist))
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

// Use the system's in-app browser for provider-hosted search and account flows.
// 1-Wave receives neither cookies nor page contents from this browser.
struct YouTubeSite: View {
    let label: String
    let url: URL
    @EnvironmentObject private var player: Player
    @State private var open = false

    var body: some View {
        Button {
            if player.playing { player.pause() }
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
struct YouTubePlayer: UIViewRepresentable {
    let media: YouTube.Result
    @Binding var status: EmbedStatus
    var active: Bool

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var state: Binding<EmbedStatus>
        var active = true
        init(_ state: Binding<EmbedStatus>) { self.state = state }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let value = message.body as? String else { return }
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
            onReady:function(){report('ready')},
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

    func makeCoordinator() -> Coordinator { Coordinator($status) }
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

struct YouTubeWatch: View {
    let result: YouTube.Result
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @State private var status: EmbedStatus = .loading
    @State private var revision = 0
    @State private var timedOut = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:16) {
                    Color.black.aspectRatio(16.0/9.0,contentMode:.fit).frame(minHeight:200)
                        .overlay { YouTubePlayer(media:result,status:$status,active:phase == .active).id(revision) }
                    Text(result.title).font(.headline).multilineTextAlignment(.center)
                    if !result.author.isEmpty { Text(result.author).foregroundStyle(.secondary) }
                    switch status {
                    case .loading:
                        if timedOut { retry("The player is taking longer than expected.") }
                        else { ProgressView("Loading YouTube…") }
                    case .failed(let message): retry(message)
                    case .ready: Text("Tap play in the video.").accessibilityIdentifier("yt-ready")
                    case .playing: Text("Playing on YouTube").accessibilityIdentifier("yt-playing")
                    case .paused: Text("Paused")
                    case .ended: Text("Playback ended")
                    }
                    if let url = secure(result.page.absoluteString.replacingOccurrences(of:"https://music.youtube.com/",with:"https://m.youtube.com/")) {
                        YouTubeSite(label:"Watch on YouTube",url:url)
                    }
                    YouTubeSite(label:"YouTube Music",url:result.page)
                }.padding(.bottom,24)
            }
            .navigationTitle("YouTube").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task(id:revision) {
                do { try await Task.sleep(nanoseconds:18_000_000_000) } catch { return }
                timedOut = true
            }
        }
    }
    @ViewBuilder private func retry(_ message: String) -> some View {
        Text(message).multilineTextAlignment(.center).padding(.horizontal)
        Button("Try again") { timedOut = false; status = .loading; revision += 1 }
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
        if player.playing { player.pause() }
        selected = result
    }
}
