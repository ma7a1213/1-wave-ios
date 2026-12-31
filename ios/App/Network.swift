import Foundation
import CryptoKit
import Security
import WaveCore

typealias Object = [String: Any]
extension Dictionary where Key == String, Value == Any {
    func text(_ key: String) -> String {
        if let list = self[key] as? [String] { return list.first ?? "" }
        if let number = self[key] as? NSNumber { return number.stringValue }
        return self[key] as? String ?? ""
    }
    func rows(_ key: String) -> [Object] { self[key] as? [Object] ?? [] }
    func object(_ key: String) -> Object { self[key] as? Object ?? [:] }
}

func secure(_ string: String) -> URL? {
    guard let url = URL(string: string), url.scheme?.lowercased() == "https",
          url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
    return url
}

func endpoint(_ base: String, _ query: [String: String]) throws -> URL {
    guard var parts = URLComponents(string: base) else { throw URLError(.badURL) }
    parts.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
    parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
    guard let url = secure(parts.string ?? "") else { throw URLError(.badURL) }
    return url
}

enum Network {
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpAdditionalHeaders = ["User-Agent": "1-Wave-iOS/1.0 (https://github.com/ma7a1213/1-wave-ios)"]
        configuration.timeoutIntervalForRequest = 20
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()

    static func data(_ url: URL, limit: Int = 12_000_000) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              http.url?.scheme == "https", data.count <= limit else { throw URLError(.badServerResponse) }
        return data
    }

    static func json(_ url: URL) async throws -> Object {
        let bytes = try await data(url)
        guard let object = try JSONSerialization.jsonObject(with: bytes) as? Object else { throw URLError(.cannotParseResponse) }
        return object
    }
}

struct Account: Codable {
    let address: String
    let user: String
    var password: String
    var identity: String { SHA256.hash(data: Data((address + "\n" + user).utf8)).map { String(format: "%02x", $0) }.joined() }
    static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "org.onewave.community.ios",
         kSecAttrAccount as String: "Subsonic"]
    }
    static func load() -> Self? {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
    static func store(_ account: Self?) throws {
        guard let account else {
            let result = SecItemDelete(query as CFDictionary)
            guard result == errSecSuccess || result == errSecItemNotFound else { throw Failure("Couldn’t clear Keychain.") }
            return
        }
        let values: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(account),
                                      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var result = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if result == errSecItemNotFound { result = SecItemAdd(query.merging(values) { _, new in new } as CFDictionary, nil) }
        guard result == errSecSuccess else { throw Failure("Keychain could not save the account.") }
    }
    func url(_ method: String, _ params: [String: String] = [:]) throws -> URL {
        guard let host = secure(address), host.query == nil, host.fragment == nil, !user.isEmpty, !password.isEmpty else {
            throw Failure("Enter an HTTPS server address, username and password.")
        }
        let salt = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        // Subsonic 1.16.1 token authentication. Never persist authenticated URLs.
        let token = Insecure.MD5.hash(data: Data((password + salt).utf8)).map { String(format: "%02x", $0) }.joined()
        let auth = ["u": user, "s": salt, "t": token, "v": "1.16.1", "c": "1-wave", "f": "json"]
        return try endpoint(host.appendingPathComponent("rest/\(method).view").absoluteString,
                            auth.merging(params) { old, _ in old })
    }
    func ask(_ method: String, _ params: [String: String] = [:]) async throws -> Object {
        let response = try await Network.json(url(method, params)).object("subsonic-response")
        guard response.text("status") == "ok" else { throw Failure("Server rejected \(method). Check the account and permissions.") }
        return response
    }
    func songs(_ query: String) async throws -> [Song] {
        let rows: [Object]
        if query.isEmpty {
            rows = try await ask("getRandomSongs", ["size":"60"]).object("randomSongs").rows("song")
        } else {
            rows = try await ask("search3", ["query":query, "songCount":"150"]).object("searchResult3").rows("song")
        }
        return tracks(rows)
    }

    func tracks(_ rows: [Object]) -> [Song] {
        let prefix = identity + ":"
        return rows.compactMap { item in
            let id = item.text("id")
            guard !id.isEmpty else { return nil }
            return Song(id: prefix + id, title: item.text("title"), artist: item.text("artist"), album: item.text("album"),
                        source: .server, serverID: id, coverID: item["coverArt"] as? String,
                        quality: item.text("suffix").uppercased(), seconds: Int(item.text("duration")) ?? 0, canSave: true)
        }
    }
    func collections(_ mode: String) async throws -> [ServerCollection] {
        let items: [Object]
        if mode == "Playlists" {
            items = try await ask("getPlaylists").object("playlists").rows("playlist")
        } else {
            let types = ["New releases":"newest","Recently played":"recent","Most played":"frequent","Albums":"alphabeticalByName"]
            items = try await ask("getAlbumList2",["type":types[mode] ?? "newest","size":"500"]).object("albumList2").rows("album")
        }
        return items.compactMap { item in
            guard !item.text("id").isEmpty else { return nil }
            return ServerCollection(id:item.text("id"),title:item.text("name"),artist:item.text("artist"),
                                    coverID:item["coverArt"] as? String,playlist:mode == "Playlists")
        }
    }

    func open(_ collection: ServerCollection) async throws -> [Song] {
        let params = ["id":collection.id]
        if collection.playlist { return try await tracks(ask("getPlaylist",params).object("playlist").rows("entry")) }
        return try await tracks(ask("getAlbum",params).object("album").rows("song"))
    }

    func lyrics(_ id: String) async throws -> String {
        let result = try await ask("getLyricsBySongId", ["id":id])
        guard let version = result.object("lyricsList").rows("structuredLyrics").first else { throw Failure("No server lyrics found.") }
        let offset = Int(version.text("offset")) ?? 0
        return version.rows("line").prefix(5000).map { line in
            let words = line.text("value")
            guard let time = Int(line.text("start")), (0...86400000).contains(time) else { return words }
            let ms = max(0, time - min(60000, max(-60000, offset)))
            return String(format:"[%02d:%02d.%03d]", ms / 60000, ms / 1000 % 60, ms % 1000) + words
        }.joined(separator:"\n")
    }
}

struct ServerCollection: Identifiable {
    let id: String
    let title: String
    let artist: String
    let coverID: String?
    let playlist: Bool
}

struct Record: Identifiable {
    let id: String
    let title: String
    let artist: String
    var art: URL? { secure("https://archive.org/services/img/" + id) }

    static func search(_ query: String, concerts: Bool, latest: Bool = false) async throws -> [Self] {
        let words = query.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator:" ")
        let collection = concerts ? "collection:etree" : "collection:netlabels AND licenseurl:(*creativecommons.org*)"
        let filter = words.isEmpty ? "" : " AND (title:(\(words)) OR creator:(\(words)) OR subject:(\(words)))"
        let url = try endpoint("https://archive.org/advancedsearch.php", [
            "q":collection + " AND mediatype:audio AND format:(Flac OR \"24bit Flac\") AND NOT collection:stream_only" + filter,
            "fl[]":"identifier,title,creator", "sort[]":latest ? "publicdate desc" : "downloads desc", "rows":"40", "output":"json"])
        return try await Network.json(url).object("response").rows("docs").compactMap { item in
            let id = item.text("identifier")
            guard id.range(of: #"^[A-Za-z0-9_-][A-Za-z0-9._-]*$"#, options:.regularExpression) != nil else { return nil }
            return Self(id: id, title: item.text("title"), artist: item.text("creator"))
        }
    }

    func songs() async throws -> [Song] {
        let result = try await Network.json(endpoint("https://archive.org/metadata/" + id, [:]))
        let meta = result.object("metadata")
        let licence = Music().licence(url: meta.text("licenseurl"))
        let collections = meta["collection"] as? [String] ?? [meta.text("collection")]
        guard !collections.contains("stream_only"), !["true","1"].contains(meta.text("access-restricted-item")),
              licence != nil || collections.contains("etree") else { throw Failure("No public files available.") }
        let files = result.rows("files").filter { !["true","1"].contains($0.text("private")) }
        let format = ["24bit Flac", "Flac", "VBR MP3", "MP3"].first { f in files.contains { $0.text("format") == f } }
        guard let format else { throw Failure("No compatible files available.") }
        return files.filter { $0.text("format") == format }.sorted {
            $0.text("name").localizedStandardCompare($1.text("name")) == .orderedAscending
        }.compactMap { file in
            let name = file.text("name")
            guard !name.isEmpty, !name.split(separator:"/").contains(".."),
                  let url = secure("https://archive.org/download/" + id)?.appendingPathComponent(name) else { return nil }
            return Song(id: url.absoluteString, title: file.text("title").isEmpty ? name : file.text("title"),
                        artist: file.text("artist").isEmpty ? artist : file.text("artist"), album: title, source: .archive,
                        remote: url, art: art, quality: format, seconds: Int(file.text("length").split(separator:".").first ?? "") ?? 0,
                        licence: licence ?? "Live Music Archive • See artist policy", page: secure("https://archive.org/details/" + id),
                        canSave: licence != nil)
        }
    }
}

enum Directory {
    static func radio(_ query: String) async throws -> [Song] {
        let url = try endpoint("https://de1.api.radio-browser.info/json/stations/search",
                               ["name":query, "hidebroken":"true", "limit":"200", "order":"clickcount", "reverse":"true"])
        let data = try await Network.data(url)
        guard let rows = try JSONSerialization.jsonObject(with:data) as? [Object] else { throw URLError(.cannotParseResponse) }
        return rows.compactMap { row in
            guard let stream = secure(row.text("url_resolved")) else { return nil }
            return Song(id:stream.absoluteString, title:row.text("name"), artist:row.text("country"), source:.radio,
                        remote:stream, art:secure(row.text("favicon")), quality:row.text("codec"))
        }
    }

    static let stations: [Song] = {
        guard let url = Bundle.main.url(forResource:"Stations", withExtension:"tsv"),
              let text = try? String(contentsOf:url, encoding:.utf8) else { return [] }
        return text.split(separator:"\n").compactMap { line in
            let row = line.split(separator:"\t", omittingEmptySubsequences:false).map(String.init)
            guard row.count >= 7, let url = secure(row[1]) else { return nil }
            return Song(id:row[1], title:row[0], artist:[row[2],row[3],row[4],row[5]].filter { !$0.isEmpty }.joined(separator:" · "),
                        source:.radio, remote:url, quality:row[6])
        }
    }()

    static func commons(_ query: String) async throws -> [Song] {
        let url = try endpoint("https://commons.wikimedia.org/w/api.php", [
            "action":"query", "format":"json", "generator":"search", "gsrnamespace":"6", "gsrlimit":"40",
            "gsrsearch":"filemime:flac " + (query.isEmpty ? "classical" : query),
            "prop":"imageinfo", "iiprop":"url|extmetadata"])
        let response = try await Network.json(url)
        if response["error"] != nil { throw Failure("Wikimedia Commons search is busy. Please try again.") }
        let pages = response.object("query").object("pages")
        return pages.values.compactMap { item in
            guard let page = item as? Object, let info = page.rows("imageinfo").first,
                  let stream = secure(info.text("url")), stream.host == "upload.wikimedia.org" else { return nil }
            let meta = info.object("extmetadata")
            let author = meta.object("Artist").text("value").replacingOccurrences(of:"<[^>]+>", with:"", options:.regularExpression)
            let licence = meta.object("LicenseShortName").text("value")
            guard !author.isEmpty, !licence.isEmpty else { return nil }
            return Song(id:stream.absoluteString, title:String(page.text("title").dropFirst(5)), artist:author, source:.commons,
                        remote:stream, quality:stream.pathExtension.uppercased(), licence:licence, page:secure(info.text("descriptionurl")),
                        canSave:Music().licence(url:meta.object("LicenseUrl").text("value")) != nil || licence == "Public domain")
        }
    }
}
