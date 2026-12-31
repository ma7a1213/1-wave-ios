import AVFoundation
import ImageIO
import SwiftUI
import CryptoKit

enum Covers {
    static let memory: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 40_000_000
        return cache
    }()
    static let folder = FileManager.default.urls(for:.cachesDirectory, in:.userDomainMask)[0].appendingPathComponent("Art")

    static func image(_ song: Song, account: Account?) async -> UIImage? {
        guard let identifier = song.art?.absoluteString ?? song.coverID.map({ song.id + $0 }) else { return nil }
        let key = identifier as NSString
        if let image = memory.object(forKey:key) { return image }
        let hash = SHA256.hash(data:Data(identifier.utf8)).map { String(format:"%02x",$0) }.joined()
        let disk = folder.appendingPathComponent(hash)
        do {
            let data: Data
            if song.art?.scheme == "cover" {
                data = try Data(contentsOf:Library.root.appendingPathComponent(song.id + ".art"))
            } else if let cached = try? Data(contentsOf:disk) { data = cached }
            else if let id = song.coverID, let account, song.id.hasPrefix(account.identity + ":") {
                data = try await Network.data(account.url("getCoverArt", ["id":id,"size":"720"]))
            } else if let art = song.art, art.scheme == "https" { data = try await Network.data(art) }
            else { return nil }
            try Task.checkCancellation()
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways:true, kCGImageSourceThumbnailMaxPixelSize:800,
                    kCGImageSourceCreateThumbnailWithTransform:true, kCGImageSourceShouldCacheImmediately:true
                  ] as CFDictionary) else { return nil }
            let image = UIImage(cgImage:thumb)
            memory.setObject(image, forKey:key, cost:thumb.bytesPerRow * thumb.height)
            if song.art?.scheme == "https" && !FileManager.default.fileExists(atPath:disk.path) {
                try? FileManager.default.createDirectory(at:folder, withIntermediateDirectories:true)
                try? image.jpegData(compressionQuality:0.85)?.write(to:disk, options:.atomic)
            }
            return image
        } catch { return nil }
    }
}

extension Player {
    func favorite(_ song: Song) {
        library.remember([song])
        if library.favorites.contains(song.id) { library.favorites.removeAll { $0 == song.id } }
        else {
            library.favorites.insert(song.id, at:0)
            if UserDefaults.standard.bool(forKey:"keepLiked") { download(song) }
        }
        UIImpactFeedbackGenerator(style:.light).impactOccurred()
        save()
    }

    func enqueue(_ song: Song, next: Bool) {
        library.remember([song])
        if next && !library.queue.isEmpty { library.queue.insert(song.id, at:library.index+1) }
        else { library.queue.append(song.id) }
        preload()
        save()
    }

    func add(_ song: Song, to list: UUID) {
        guard let index = library.lists.firstIndex(where: { $0.id == list }) else { return }
        library.remember([song])
        library.lists[index].songs.append(song.id)
        save()
    }

    func removeFile(_ song: Song) {
        guard let file = local(song) else { return }
        if library.current?.id == song.id { stop() }
        do {
            try FileManager.default.removeItem(at:file)
            library.files.removeValue(forKey:song.id)
            if song.source == .files {
                try? FileManager.default.removeItem(at:Library.root.appendingPathComponent(song.id + ".art"))
                library.tracks.removeValue(forKey:song.id)
                library.lyrics.removeValue(forKey:song.id)
                library.favorites.removeAll { $0 == song.id }
                library.history.removeAll { $0 == song.id }
                library.plays.removeValue(forKey:song.id)
                for i in library.lists.indices { library.lists[i].songs.removeAll { $0 == song.id } }
                let prior = library.queue.prefix(library.index).filter { $0 == song.id }.count
                library.queue.removeAll { $0 == song.id }
                library.index = max(0,min(library.index - prior, library.queue.count - 1))
            }
            preload()
            save()
        } catch { self.error = error.localizedDescription }
    }

    func receive(_ result: Result<[URL],Error>, lyricsFor id: String? = nil) async {
        do {
            let urls = try result.get()
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let id {
                    let data = try Files.read(url, limit:1_000_000)
                    guard let text = String(data:data, encoding:.utf8) else { throw Failure("Choose UTF-8 lyrics.") }
                    library.lyrics[id] = text
                } else if ["json","csv","txt","tsv","xml","plist"].contains(url.pathExtension.lowercased()) {
                    let snapshot = library
                    let (lists,total) = try await Task.detached {
                        let transfers = try Transfer.read(url)
                        let index = Transfer.index(snapshot)
                        let lists = transfers.compactMap { try? $0.match(using:index) }
                        return (lists,transfers.reduce(0) { $0 + $1.songs.count })
                    }.value
                    guard !lists.isEmpty else { throw Failure("No matching songs. Import the music first.") }
                    let matches = lists.reduce(0) { $0 + $1.songs.count }
                    library.lists.append(contentsOf:lists)
                    if matches < total { error = "Matched \(matches) of \(total) songs. Missing or ambiguous titles were skipped." }
                } else {
                    let (song, name) = try await Files.importSong(url)
                    library.remember([song])
                    library.files[song.id] = name
                }
                save()
            }
        } catch { self.error = error.localizedDescription }
    }

    func download(_ song: Song) {
        let id = song.id
        guard song.canSave, downloads[id] == nil, local(song) == nil else { return }
        do {
            let address = try url(song, download:true)
            let ext = song.source == .server ? song.quality.lowercased() : address.pathExtension.lowercased()
            guard ["flac","mp3","m4a","mp4","wav","aiff","aac","alac","caf"].contains(ext) else {
                throw Failure("Unsupported download format.")
            }
            library.remember([song])
            failed.remove(id)
            progress[id] = 0
            let name = UUID().uuidString + "." + ext
            let target = Library.root.appendingPathComponent(name)
            var request = URLRequest(url:address)
            request.allowsCellularAccess = !(UserDefaults.standard.object(forKey:"wifiOnly") as? Bool ?? true)
            let task = Network.session.downloadTask(with:request) { [weak self] file, response, failure in
                let moved: Bool
                if let file, let response = response as? HTTPURLResponse, response.statusCode == 200,
                   response.url?.scheme == "https", failure == nil {
                    do { try FileManager.default.moveItem(at:file, to:target); moved = true }
                    catch { moved = false }
                } else { moved = false }
                Task { @MainActor in
                    guard let self else { return }
                    let playable = moved ? (try? await AVURLAsset(url:target).loadTracks(withMediaType:.audio)) : nil
                    guard self.downloads[id]?.taskDescription == name else {
                        if moved { try? FileManager.default.removeItem(at:target) }
                        return
                    }
                    if playable?.isEmpty == false {
                        self.library.files[id] = name
                        self.save()
                    } else {
                        if moved { try? FileManager.default.removeItem(at:target) }
                        self.failed.insert(id)
                    }
                    self.finish(id)
                }
            }
            task.taskDescription = name
            downloads[id] = task
            monitoring[id] = task.progress.observe(\.fractionCompleted, options:.new) { [weak self] progress,_ in
                let value = progress.fractionCompleted
                Task { @MainActor in
                    if self?.downloads[id]?.taskDescription == name { self?.progress[id] = value }
                }
            }
            task.resume()
        } catch { self.error = error.localizedDescription }
    }

    func finish(_ id: String) {
        monitoring.removeValue(forKey:id)
        downloads.removeValue(forKey:id)?.cancel()
        progress.removeValue(forKey:id)
    }
}
