import Foundation
import Security
import SwiftUI

struct Listing: Identifiable, Codable {
    let kind: String
    let number: String
    let title: String
    let artist: String
    let album: String
    let image: URL?
    let seconds: Int

    var id: String { kind + "/" + number }
    var display: Song {
        Song(id:"deezer:" + id,title:title,artist:artist,album:album,source:.files,art:image,seconds:seconds)
    }
    var link: URL { URL(string:"https://www.deezer.com/")!.appendingPathComponent(id) }

    init?(_ item: Object, parent: Listing? = nil) {
        let type = item.text("type")
        let identifier = item.text("id")
        guard ["track","album","artist","playlist"].contains(type), UInt64(identifier) != nil else { return nil }
        kind = type
        number = identifier
        title = item.text(type == "artist" ? "name" : "title")
        guard !title.isEmpty else { return nil }
        let author = item.object("artist").text("name")
        artist = type == "artist" ? "Artist" : type == "playlist" ? item.object("user").text("name") :
            (author.isEmpty ? parent?.artist ?? "" : author)
        album = item.object("album")["title"] as? String ?? (parent?.kind == "album" ? parent?.title ?? "" : "")
        seconds = Int(item.text("duration")) ?? 0
        image = secure(item.object("album").text("cover_big")) ?? secure(item.text("picture_big")) ??
            secure(item.text("cover_big")) ?? parent?.image
    }
}

struct CatalogPage: Codable {
    var items: [Listing]
    var next: Int?
}

actor Catalog {
    static let shared = Catalog()
    private var cache: [URL:(Date,CatalogPage)] = [:]

    func page(_ path: String, query: String = "", offset: Int = 0, limit: Int = 25,
              parent: Listing? = nil, refresh: Bool = false) async throws -> CatalogPage {
        var params = ["index":String(offset),"limit":String(limit)]
        if !query.isEmpty { params["q"] = query }
        let url = try endpoint("https://api.deezer.com/" + path,params)
        if !refresh, let (date,page) = cache[url], Date().timeIntervalSince(date) < 300 { return page }
        let payload = try await Network.json(url)
        if payload["error"] != nil {
            throw Failure("Deezer · " + payload.object("error").text("message"))
        }
        if payload["data"] == nil, let item = Listing(payload) {
            return CatalogPage(items:[item],next:nil)
        }
        guard let rows = payload["data"] as? [Object] else { throw URLError(.cannotParseResponse) }
        let items = rows.compactMap { Listing($0,parent:parent) }
        let count = offset + rows.count
        let total = Int(payload.text("total")) ?? 0
        let more = !rows.isEmpty && (payload["next"] is String || count < total)
        let result = CatalogPage(items:items,next:more ? count : nil)
        if cache.count >= 96, let oldest = cache.min(by:{ $0.value.0 < $1.value.0 })?.key {
            cache.removeValue(forKey:oldest)
        }
        cache[url] = (Date(), result)
        return result
    }

    static func selection(_ text: String) -> String? {
        guard let url = secure(text), ["deezer.com","www.deezer.com","api.deezer.com"].contains(url.host ?? "") else { return nil }
        let pieces = url.path.split(separator:"/")
        guard pieces.count >= 2, let last = pieces.last, UInt64(last) != nil else { return nil }
        let kind = String(pieces[pieces.count-2])
        guard ["track","album","artist","playlist"].contains(kind) else { return nil }
        return kind + "/" + last
    }

    static func lyrics(_ song: Song) async throws -> String {
        var params = ["artist_name":song.artist,"track_name":song.title]
        if !song.album.isEmpty { params["album_name"] = song.album }
        if song.seconds > 0 { params["duration"] = String(song.seconds) }
        let exact = try endpoint("https://lrclib.net/api/get",params)
        if let result = try? await Network.json(exact) {
            if let value = result["syncedLyrics"] as? String, !value.isEmpty { return value }
            if let value = result["plainLyrics"] as? String, !value.isEmpty { return value }
        }
        try Task.checkCancellation()
        let search = try endpoint("https://lrclib.net/api/search",["artist_name":song.artist,"track_name":song.title])
        if let data = try? await Network.data(search), let rows = try? JSONSerialization.jsonObject(with:data) as? [Object] {
            let matches = rows.filter {
                $0.text("trackName").localizedCaseInsensitiveCompare(song.title) == .orderedSame &&
                $0.text("artistName").localizedCaseInsensitiveCompare(song.artist) == .orderedSame &&
                (song.seconds == 0 || abs((Double($0.text("duration")) ?? 0) - Double(song.seconds)) <= 5)
            }
            for key in ["syncedLyrics","plainLyrics"] {
                if let words = matches.map({ $0.text(key) }).first(where:{ !$0.isEmpty }) { return words }
            }
        }
        try Task.checkCancellation()
        var safe = CharacterSet.alphanumerics
        safe.insert(charactersIn:"-_~")
        let parts = [song.artist,song.title].compactMap { $0.addingPercentEncoding(withAllowedCharacters:safe) }
        if parts.count == 2, !parts.contains(""), let url = secure("https://api.lyrics.ovh/v1/" + parts.joined(separator:"/")),
           let result = try? await Network.json(url), !result.text("lyrics").isEmpty { return result.text("lyrics") }
        throw Failure("No matching lyrics found. You can also import an LRC file.")
    }
}

enum YouTube {
    static var query: [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"org.onewave.community.ios",
         kSecAttrAccount as String:"YouTubeData"]
    }

    static func key() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary,&result) == errSecSuccess, let bytes = result as? Data else { return nil }
        return String(data:bytes,encoding:.utf8)
    }

    static func save(_ value: String) throws {
        if value.isEmpty {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure("Unable to remove the API key.") }
            return
        }
        let values: [String:Any] = [kSecValueData as String:Data(value.utf8),
                                    kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary,values as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(query.merging(values) { _,new in new } as CFDictionary,nil) }
        guard status == errSecSuccess else { throw Failure("Couldn’t save the API key.") }
    }

    struct Result: Identifiable {
        let id: String
        let title: String
        let author: String
        let image: URL?
        let page: URL
    }

    // Match the original share hosts. Send only the identifier to the official player.
    static func sharedMedia(_ text: String) -> Result? {
        guard let url = secure(text), let host = url.host?.lowercased(), (url.port ?? 443) == 443,
              ["youtu.be","youtube.com","www.youtube.com","m.youtube.com","music.youtube.com"].contains(host),
              let components = URLComponents(url:url,resolvingAgainstBaseURL:false) else { return nil }
        let parts = url.path.split(separator:"/")
        let fields = components.queryItems ?? []
        var video = fields.first { $0.name == "v" }?.value
        if host == "youtu.be" { video = parts.first.map(String.init) }
        else if parts.count > 1 && ["shorts","embed","live"].contains(String(parts[0])) { video = String(parts[1]) }
        if let id = video, id.range(of:"^[A-Za-z0-9_-]{11}$",options:.regularExpression) != nil,
           let link = secure("https://music.youtube.com/watch?v=" + id) {
            return Result(id:id,title:"YouTube video",author:"YouTube",image:nil,page:link)
        }
        if let id = fields.first(where:{ $0.name == "list" })?.value,
           id.range(of:"^[A-Za-z0-9_-]{1,200}$",options:.regularExpression) != nil,
           let link = secure("https://music.youtube.com/playlist?list=" + id) {
            return Result(id:id,title:"YouTube playlist",author:"YouTube",image:nil,page:link)
        }
        return nil
    }

    static func site(_ text: String, music: Bool) -> URL? {
        let term = text.trimmingCharacters(in:.whitespacesAndNewlines)
        if term.isEmpty { return secure(music ? "https://music.youtube.com/" : "https://m.youtube.com/") }
        return try? endpoint(music ? "https://music.youtube.com/search" : "https://m.youtube.com/results",
                             [(music ? "q" : "search_query"):term])
    }

    static func request(_ text: String, type: String, token: String?, key: String) throws -> URLRequest {
        let charts = text.isEmpty
        var params = ["part":charts ? "snippet,status" : "snippet","maxResults":"25"]
        if let country = Locale.current.region?.identifier, country.count == 2 { params["regionCode"] = country }
        if charts {
            params["chart"] = "mostPopular"
            params["videoCategoryId"] = "10"
        } else {
            params["type"] = type
            params["q"] = text
            if type == "video" {
                params["videoCategoryId"] = "10"
                params["videoEmbeddable"] = "true"
                params["videoSyndicated"] = "true"
            }
        }
        params["pageToken"] = token
        let address = try endpoint("https://www.googleapis.com/youtube/v3/" + (charts ? "videos" : "search"),params)
        var request = URLRequest(url:address)
        request.setValue(key,forHTTPHeaderField:"X-Goog-Api-Key")
        request.setValue(Bundle.main.bundleIdentifier,forHTTPHeaderField:"X-Ios-Bundle-Identifier")
        return request
    }

    static func search(_ text: String, type: String, token: String?, key: String) async throws -> ([Result],String?) {
        let charts = text.isEmpty
        let request = try Self.request(text,type:type,token:token,key:key)
        let (data,response) = try await Network.session.data(for:request)
        guard data.count <= 4_000_000, let json = try JSONSerialization.jsonObject(with:data) as? Object else {
            throw URLError(.cannotParseResponse)
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let reason = json.object("error").rows("errors").first?.text("reason") ?? "Access denied"
            throw Failure("YouTube · \(reason). Check the key, quota and YouTube Data API access.")
        }
        let kind = charts ? "video" : type
        let items = json.rows("items").compactMap { item -> Result? in
            if charts, item.object("status")["embeddable"] as? Bool != true { return nil }
            let snippet = item.object("snippet")
            let id = charts ? item.text("id") : item.object("id").text(kind + "Id")
            guard !id.isEmpty, id.range(of:"^[a-zA-Z0-9_-]+$",options:.regularExpression) != nil else { return nil }
            let path = kind == "video" ? "watch?v=" : kind == "playlist" ? "playlist?list=" : "channel/"
            guard let link = secure("https://music.youtube.com/" + path + id) else { return nil }
            let title = snippet.text("title")
                .replacingOccurrences(of:"&quot;",with:"\"")
                .replacingOccurrences(of:"&#39;",with:"'")
                .replacingOccurrences(of:"&lt;",with:"<")
                .replacingOccurrences(of:"&gt;",with:">")
                .replacingOccurrences(of:"&amp;",with:"&")
            return Result(id:id,title:title,author:snippet.text("channelTitle"),
                          image:secure(snippet.object("thumbnails").object("medium").text("url")),page:link)
        }
        return (items,json["nextPageToken"] as? String)
    }
}

struct YouTubeSettings: View {
    @State private var key = ""
    @State private var connected = YouTube.key() != nil
    @State private var busy = false
    @EnvironmentObject var p: Player
    var body: some View {
        Form {
            Section {
                SecureField("YouTube Data API v3 key",text:$key).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(busy ? "Checking…" : "Verify and save") {
                    let value = key.trimmingCharacters(in:.whitespacesAndNewlines)
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            _ = try await YouTube.search("",type:"video",token:nil,key:value)
                            try YouTube.save(value)
                            key = ""
                            connected = true
                        } catch { p.error = error.localizedDescription }
                    }
                }.disabled(key.isEmpty || busy)
                if connected {
                    Button("Remove saved key",role:.destructive) {
                        do { try YouTube.save(""); connected = false } catch { p.error = error.localizedDescription }
                    }
                }
            } footer: {
                Text("Optional. Search the official sites inside 1-Wave without a key. A YouTube Data API v3 key adds native results and charts. It stays in Keychain and is sent only to Google.")
            }
            Link("Google API credentials",destination:URL(string:"https://console.cloud.google.com/apis/credentials")!)
        }.navigationTitle("YouTube")
    }
}
