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
    if !query.isEmpty { parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name:$0.key,value:$0.value) } }
    parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
    guard let url = secure(parts.string ?? "") else { throw URLError(.badURL) }
    return url
}

enum Network {
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpAdditionalHeaders = ["User-Agent": "1-Wave-iOS/1.2 (https://github.com/ma7a1213/1-wave-ios)"]
        configuration.timeoutIntervalForRequest = 20
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()

    static func data(_ url: URL, limit: Int = 12_000_000) async throws -> Data {
        guard secure(url.absoluteString) != nil else { throw URLError(.badURL) }
        for attempt in 0...2 {
            try Task.checkCancellation()
            do {
                let (data,response) = try await session.data(from:url)
                guard let http = response as? HTTPURLResponse, http.url?.scheme == "https",
                      data.count <= limit else { throw URLError(.badServerResponse) }
                if (200...299).contains(http.statusCode) { return data }
                if [429,502,503,504].contains(http.statusCode), attempt < 2 {
                    let delay = Int(http.value(forHTTPHeaderField:"Retry-After") ?? "") ?? (attempt+1)
                    guard delay <= 8 else { throw Failure("Service busy. Try again later.") }
                    try await Task.sleep(nanoseconds:UInt64(max(1,delay))*1_000_000_000)
                    continue
                }
                throw Failure("\(url.host ?? "Provider") returned HTTP \(http.statusCode).")
            } catch let error as URLError where [.networkConnectionLost,.timedOut,.cannotConnectToHost].contains(error.code) && attempt < 2 {
                try await Task.sleep(nanoseconds:UInt64(attempt+1)*750_000_000)
            }
        }
        throw URLError(.cannotLoadFromNetwork)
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
    func songs(_ query: String, offset: Int = 0) async throws -> [Song] {
        let rows: [Object]
        if query.isEmpty {
            rows = try await ask("getRandomSongs", ["size":"60"]).object("randomSongs").rows("song")
        } else {
            rows = try await ask("search3", ["query":query, "songCount":"60", "songOffset":String(offset), "artistCount":"0","albumCount":"0"]).object("searchResult3").rows("song")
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
    func collections(_ mode: String, offset: Int = 0) async throws -> [ServerCollection] {
        let items: [Object]
        if mode == "Playlists" {
            items = try await ask("getPlaylists").object("playlists").rows("playlist")
        } else {
            let types = ["New releases":"newest","Recently played":"recent","Most played":"frequent","Albums":"alphabeticalByName"]
            items = try await ask("getAlbumList2",["type":types[mode] ?? "newest","size":"100","offset":String(offset)]).object("albumList2").rows("album")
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

    func lyrics(_ id: String, for song: Song) async throws -> String {
        if let text = try? await structuredLyrics(id), !text.isEmpty { return text }
        try Task.checkCancellation()
        let result = try await ask("getLyrics",["artist":song.artist,"title":song.title])
        let value = result.object("lyrics").text("value")
        guard !value.isEmpty else { throw Failure("No server lyrics found.") }
        return value
    }

    private func structuredLyrics(_ id: String) async throws -> String {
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

    static func search(_ query: String, concerts: Bool, latest: Bool = false, page: Int = 1, recordings: Bool = false) async throws -> [Self] {
        let words = query.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator:" ")
        let collection = concerts ? "collection:etree" : "collection:netlabels AND licenseurl:(*creativecommons.org*)"
        let filter = words.isEmpty ? "" : " AND (title:(\(words)) OR creator:(\(words)) OR subject:(\(words)))"
        let open = "licenseurl:(*creativecommons.org*) AND format:(Flac OR \"24bit Flac\" OR \"VBR MP3\" OR MP3)"
        let restricted = collection + " AND format:(Flac OR \"24bit Flac\")"
        // Archive classifies Live Music Archive shows separately from ordinary audio.
        let media = concerts ? "etree" : "audio"
        let expression = (recordings ? open : restricted) + " AND mediatype:" + media + " AND NOT collection:stream_only" + filter
        let url = try endpoint("https://archive.org/advancedsearch.php", [
            "q":expression, "page":String(page), "fl[]":"identifier,title,creator,licenseurl",
            "sort[]":latest ? "publicdate desc" : "downloads desc", "rows":"40", "output":"json"])
        return try await Network.json(url).object("response").rows("docs").compactMap { item in
            if !concerts && Music().licence(url:item.text("licenseurl")) == nil { return nil }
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
    static func radio(_ query: String, lossless: Bool = false, offset: Int = 0) async throws -> [Song] {
        var params = ["name":query,"hidebroken":"true","limit":"200","order":"clickcount","reverse":"true","offset":String(offset)]
        if lossless { params["codec"] = "FLAC" }
        for host in ["de1","de2","fi1","at1","nl1"] {
            try Task.checkCancellation()
            let url = try endpoint("https://\(host).api.radio-browser.info/json/stations/search",params)
            if let data = try? await Network.data(url), let result = try? stations(from:data) { return result }
        }
        throw Failure("Live directory unavailable. Showing bundled stations.")
    }

    static func stations(from data: Data) throws -> [Song] {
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

    static func commons(_ query: String, offset: Int = 0) async throws -> [Song] {
        let words = query.split { !$0.isLetter && !$0.isNumber }.joined(separator:" ")
        var params = [
            "formatversion":"2", "iiextmetadatafilter":"LicenseShortName|LicenseUrl|Artist|ObjectName",
            "action":"query", "format":"json", "generator":"search", "gsrnamespace":"6", "gsrlimit":"40","iiextmetadatalanguage":"en",
            "gsrsearch":"filemime:flac " + (words.isEmpty ? "classical" : words),
            "prop":"imageinfo", "iiprop":"url|size|mime|extmetadata"]
        if offset > 0 { params["gsroffset"] = String(offset) }
        let url = try endpoint("https://commons.wikimedia.org/w/api.php",params)
        var response = try await Network.json(url)
        if response.object("error").text("code") == "cirrussearch-too-busy-error" {
            try await Task.sleep(nanoseconds:3_000_000_000)
            response = try await Network.json(url)
        }
        if response["error"] != nil { throw Failure("Wikimedia Commons search is busy. Please try again.") }
        let pages = response.object("query").rows("pages")
        return pages.sorted { (Int($0.text("index")) ?? 0) < (Int($1.text("index")) ?? 0) }.compactMap { page in
            guard let info = page.rows("imageinfo").first, info.text("mime").contains("flac"),
                  let stream = secure(info.text("url")), stream.host == "upload.wikimedia.org" else { return nil }
            let meta = info.object("extmetadata")
            let author = meta.object("Artist").text("value").replacingOccurrences(of:"<[^>]+>", with:"", options:.regularExpression)
            let licence = meta.object("LicenseShortName").text("value")
            let seconds = Int(info.text("duration").split(separator:".").first ?? "") ?? 0
            guard !licence.isEmpty, !(1...44).contains(seconds) else { return nil }
            let name = meta.object("ObjectName").text("value").replacingOccurrences(of:"<[^>]+>", with:"", options:.regularExpression)
            let title = (name.isEmpty ? String(page.text("title").dropFirst(5)) : name)
                .replacingOccurrences(of:"[.]flac$",with:"",options:[.regularExpression,.caseInsensitive])
                .replacingOccurrences(of:"_",with:" ")
            guard !title.isEmpty else { return nil }
            return Song(id:stream.absoluteString, title:title, artist:author, source:.commons,
                        remote:stream, quality:"FLAC", seconds:seconds, licence:licence, page:secure(info.text("descriptionurl")),
                        canSave:Music().licence(url:meta.object("LicenseUrl").text("value")) != nil || licence == "Public domain")
        }
    }
}
