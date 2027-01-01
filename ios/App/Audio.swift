import AVFoundation
import MediaPlayer
import SwiftUI
import WaveCore

final class LocalDeck {
    let engine = AVAudioEngine()
    let node = AVAudioPlayerNode()
    let eq = AVAudioUnitEQ(numberOfBands: 10)
    let speed = AVAudioUnitTimePitch()
    let room = AVAudioUnitReverb()
    let file: AVAudioFile
    var offset = 0.0
    var length: Double { Double(file.length) / file.processingFormat.sampleRate }

    init(_ url: URL, _ state: Library) throws {
        file = try AVAudioFile(forReading:url)
        for unit in [node, eq, speed, room] as [AVAudioNode] { engine.attach(unit) }
        engine.connect(node, to:eq, format:file.processingFormat)
        engine.connect(eq, to:speed, format:nil)
        engine.connect(speed, to:room, format:nil)
        engine.connect(room, to:engine.mainMixerNode, format:nil)
        room.loadFactoryPreset(.mediumHall)
        configure(state)
    }

    func configure(_ state: Library) {
        let options = state.studio
        node.pan = options.balance
        for (i, band) in eq.bands.enumerated() {
            band.filterType = .parametric
            band.frequency = min(options.frequency[i],Float(file.processingFormat.sampleRate)*0.48)
            band.bandwidth = options.bandwidth[i]
            band.gain = state.eq[i]
            band.bypass = band.gain == 0
        }
        eq.globalGain = -max(0, state.eq.max() ?? 0)
        room.wetDryMix = state.reverb
        speed.rate = state.rate
        speed.pitch = state.pitch
    }

    func schedule(_ seconds: Double, end: @escaping () -> Void) throws {
        node.stop()
        let sample = file.processingFormat.sampleRate
        let start = AVAudioFramePosition(seconds * sample)
        guard start >= 0, start < file.length, let count = AVAudioFrameCount(exactly:file.length - start) else {
            throw Failure("This track is outside the Studio duration range.")
        }
        offset = seconds
        node.scheduleSegment(file, startingFrame:start, frameCount:count, at:nil, completionCallbackType:.dataPlayedBack) { _ in
            DispatchQueue.main.async { end() }
        }
        try engine.start()
    }

    var time: Double {
        guard let last = node.lastRenderTime, let played = node.playerTime(forNodeTime:last) else { return offset }
        return offset + Double(played.sampleTime) / played.sampleRate
    }

    func stop() {
        node.stop()
        engine.stop()
    }
}

@MainActor
final class Player: NSObject, ObservableObject {
    @Published var library = Library()
    @Published var ready = false
    @Published var account: Account?
    @Published var error: String?
    @Published var playing = false
    @Published var buffering = false
    @Published var line: String?
    private var timed: [Verse] = []
    private var original: String?
    @Published var duration = 0.0
    @Published var sleep: Date?
    @Published var abStart: Double?
    @Published var abEnd: Double?
    @Published var progress: [String:Double] = [:]
    @Published var failed = Set<String>()
    var downloads: [String:URLSessionDownloadTask] = [:]
    var monitoring: [String:NSKeyValueObservation] = [:]

    private let stream = AVQueuePlayer()
    private var deck: LocalDeck?
    private var tail: LocalDeck?
    private var fadeLength = 0.0
    private var timer: Timer?
    private var itemObserver: NSKeyValueObservation?
    private var endToken: NSObjectProtocol?
    private var failedToken: NSObjectProtocol?
    private var generation = 0
    private var resume = false
    private var recoveredAt: Date?
    private var stalledSince: Date?
    private var attempts = 0
    var streamIsAdvancing: Bool {
        stream.currentItem?.status == .readyToPlay && stream.timeControlStatus == .playing && stream.rate > 0
    }
    private var pending: Task<Void,Never>?
    private var coverTask: Task<Void,Never>?
    private var artwork: MPMediaItemArtwork?
    private var lastTick = Date()
    private var lastSave = Date()
    private var counted = false
    private var preloaded: AVPlayerItem?
    private var preloadedID: String?
    private var active: Song? { library.current }

    private var music: MPMusicPlayerController?
    private var musicPrepared = false
    private var musicStarted = false
    private var musicTimeout: Task<Void,Never>?
    private let unavailable = "Music couldn’t play this recording. Check your subscription, region and sign-in, or use the other sources on Track."

    private func loadMusic(_ song: Song, ticket: Int) {
        try? AVAudioSession.sharedInstance().setActive(false)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        playing = false
        buffering = true
        timer?.invalidate()
        pending = Task {
            do {
                let controller = MPMusicPlayerController.applicationQueuePlayer
                try await MusicLookup.queue(song,on:controller)
                guard generation == ticket, !Task.isCancelled else { return }
                music = controller
                musicTimeout = Task {
                    do { try await Task.sleep(nanoseconds:30_000_000_000) } catch { return }
                    guard generation == ticket, !musicPrepared else { return }
                    stop()
                    error = unavailable
                }
                controller.prepareToPlay { [weak self] failure in
                    Task { @MainActor in
                        guard let self, self.generation == ticket else { return }
                        self.musicTimeout?.cancel()
                        self.pending = nil
                        guard failure == nil else {
                            self.stop()
                            self.error = self.unavailable
                            return
                        }
                        self.musicPrepared = true
                        if let length = controller.nowPlayingItem?.playbackDuration, length.isFinite, length > 0 {
                            self.duration = length
                        }
                        if self.library.position > 0 { controller.currentPlaybackTime = self.library.position }
                        self.run()
                    }
                }
            } catch {
                guard generation == ticket, !Task.isCancelled else { return }
                stop()
                self.error = error.localizedDescription
            }
        }
    }

    private func startTimer() {
        lastTick = Date()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval:0.35,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func musicTime(_ controller: MPMusicPlayerController, now: Date) -> Double? {
        let seconds = controller.currentPlaybackTime
        let state = controller.playbackState
        if state == .playing, seconds.isFinite, seconds >= 0, seconds != library.position {
            musicStarted = true
            playing = true
            buffering = false
            return seconds
        }
        if musicStarted, !buffering, state == .stopped || state == .paused {
            if duration > 0 && library.position >= duration - 1.5 { advance(automatic:true) }
            else { pause() }
            return nil
        }
        if stalledSince == nil { stalledSince = now }
        if let start = stalledSince, now.timeIntervalSince(start) > 20 {
            stop()
            error = unavailable
        }
        return nil
    }

    func start() async {
        guard !ready else { return }
        do {
            let result = try await Task.detached { (try Library.read(), Account.load()) }.value
            library = result.0
            account = result.1
            ready = true
            configureCommands()
            let center = NotificationCenter.default
            center.addObserver(self, selector:#selector(interrupted), name:AVAudioSession.interruptionNotification, object:nil)
            center.addObserver(self, selector:#selector(routeChanged), name:AVAudioSession.routeChangeNotification, object:nil)
            center.addObserver(self, selector:#selector(resetAudio), name:AVAudioSession.mediaServicesWereResetNotification, object:nil)
            duration = Double(active?.seconds ?? 0)
        } catch { self.error = error.localizedDescription }
    }

    func save() {
        guard ready else { return }
        lastSave = Date()
        library.save { [weak self] message in self?.error = message }
    }

    func local(_ song: Song) -> URL? {
        library.files[song.id].map { Library.root.appendingPathComponent($0) }
    }

    func url(_ song: Song, download: Bool = false) throws -> URL {
        if let file = local(song) { return file }
        if let id = song.serverID, let account, song.id == account.identity + ":" + id {
            return try account.url(download ? "download" : "stream", ["id":id, "format":"raw"])
        }
        guard let remote = song.remote, secure(remote.absoluteString) != nil else {
            throw Failure("Reconnect the original server or import the file again.")
        }
        return remote
    }

    func play(_ songs: [Song], at index: Int = 0) {
        guard songs.indices.contains(index) else { return }
        library.remember(songs)
        library.queue = songs.map(\.id)
        library.index = index
        if library.shuffle { shuffle() }
        select()
    }

    func shuffle() {
        guard library.queue.indices.contains(library.index) else { return }
        let current = library.queue.remove(at:library.index)
        library.queue.shuffle()
        library.queue.insert(current, at:0)
        library.index = 0
        preload()
        save()
    }

    func select(_ index: Int? = nil, overlap: Double = 0) {
        if let index { library.index = index }
        guard let song = active else { stop(); return }
        abStart = nil
        abEnd = nil
        counted = false
        attempts = 0
        library.position = 0
        duration = Double(song.seconds)
        refreshArtwork(song)
        load(overlap:overlap)
        save()
    }

    private func refreshArtwork(_ song: Song) {
        line = nil
        artwork = nil
        coverTask?.cancel()
        coverTask = Task {
            guard let image = await Covers.image(song, account:account), !Task.isCancelled else { return }
            artwork = MPMediaItemArtwork(boundsSize:image.size) { _ in image }
            nowPlaying()
        }
    }

    private func clear() {
        generation += 1
        musicTimeout?.cancel()
        musicTimeout = nil
        music?.stop()
        music = nil
        musicPrepared = false
        musicStarted = false
        stalledSince = nil
        pending?.cancel()
        pending = nil
        itemObserver = nil
        if let endToken { NotificationCenter.default.removeObserver(endToken) }
        if let failedToken { NotificationCenter.default.removeObserver(failedToken) }
        stream.pause()
        stream.removeAllItems()
        preloaded = nil
        preloadedID = nil
        deck?.stop()
        deck = nil
        tail?.stop()
        tail = nil
        buffering = false
    }

    private func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode:.default, options:[])
        try session.setActive(true)
    }

    private func load(overlap: Double = 0, autoplay: Bool = true) {
        guard let song = active else { return }
        let outgoing = overlap > 0 ? deck : nil
        if outgoing != nil { deck = nil }
        clear()
        tail = outgoing
        fadeLength = overlap
        let ticket = generation
        if song.source == .music {
            if autoplay { loadMusic(song,ticket:ticket) }
            return
        }
        do {
            try activate()
            let location = try url(song)
            let studio = library.effects(for:song)
            if location.isFileURL && studio {
                let player = try LocalDeck(location, library)
                deck = player
                duration = player.length
                player.node.volume = outgoing == nil ? 1 : 0
                try player.schedule(library.position) { [weak self] in
                    guard let self, self.generation == ticket else { return }
                    self.advance(automatic:true)
                }
            } else {
                let item = AVPlayerItem(url:location)
                stream.insert(item, after:nil)
                observe(item, ticket:ticket)
                if library.position > 0 && song.source != .radio {
                    stream.seek(to: CMTime(seconds:library.position, preferredTimescale:600))
                }
                preload()
            }
            if autoplay { run() } else { pause() }
        } catch {
            clear()
            pause()
            self.error = error.localizedDescription
        }
    }

    private func observe(_ item: AVPlayerItem, ticket: Int) {
        itemObserver = item.observe(\.status, options:[.initial,.new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                guard let self, self.generation == ticket else { return }
                if item.status == .failed { self.recoverStream() }
                if item.duration.seconds.isFinite {
                    self.duration = item.duration.seconds
                    self.nowPlaying()
                }
            }
        }
        let center = NotificationCenter.default
        endToken = center.addObserver(forName:.AVPlayerItemDidPlayToEndTime, object:item, queue:.main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == ticket else { return }
                self.advance(automatic:true)
            }
        }
        failedToken = center.addObserver(forName:.AVPlayerItemFailedToPlayToEndTime, object:item, queue:.main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == ticket else { return }
                self.recoverStream()
            }
        }
    }

    func recoverStream() {
        guard playing, pending == nil else { return }
        guard attempts < 3, let active, local(active) == nil else {
            stop()
            error = "Playback failed. Check the source or connection and tap Play to retry."
            return
        }
        stream.pause()
        recoveredAt = nil
        attempts += 1
        buffering = true
        pending = Task {
            try? await Task.sleep(nanoseconds:UInt64(attempts) * 2_000_000_000)
            if !Task.isCancelled && playing { load() }
        }
    }

    func preload() {
        if let preloaded, stream.currentItem !== preloaded { stream.remove(preloaded) }
        preloaded = nil
        preloadedID = nil
        let index = library.index + 1
        guard let item = stream.currentItem, library.loop != 1, library.queue.indices.contains(index),
              let song = library.tracks[library.queue[index]], let url = local(song),
              !library.effects(for:song) else { return }
        let next = AVPlayerItem(url:url)
        guard stream.canInsert(next, after:item) else { return }
        preloadedID = song.id
        preloaded = next
        stream.insert(next, after:item)
    }

    func advance(automatic: Bool = false) {
        if automatic && library.loop == 1 { select(); return }
        let next = library.index + 1
        if library.queue.indices.contains(next) {
            if automatic, let item = preloaded, stream.currentItem === item, library.queue[next] == preloadedID {
                generation += 1
                if let endToken { NotificationCenter.default.removeObserver(endToken) }
                if let failedToken { NotificationCenter.default.removeObserver(failedToken) }
                library.index = next
                library.position = 0
                duration = Double(active?.seconds ?? 0)
                abStart = nil
                abEnd = nil
                attempts = 0
                counted = false
                if let active { refreshArtwork(active) }
                observe(item, ticket:generation)
                preload()
                run()
                save()
            } else { select(next) }
        } else if library.loop == 2 { select(0) }
        else {
            stop()
            library.position = 0
            save()
        }
    }

    func previous() {
        if library.position > 4 || library.index == 0 { seek(0) }
        else { select(library.index - 1) }
    }

    func seek(_ value: Double) {
        guard active?.source != .radio, value.isFinite else { return }
        library.position = min(max(0,value), max(0,duration - 0.05))
        if let music, musicPrepared { music.currentPlaybackTime = library.position }
        else if deck != nil { load(autoplay:playing) }
        else { stream.seek(to:CMTime(seconds:library.position, preferredTimescale:600)) }
        nowPlaying()
    }

    func applySound() {
        if let deck {
            if let active, !library.effects(for:active) {
                load(autoplay:playing)
            } else { deck.configure(library) }
        }
        else if let active, local(active) != nil, stream.currentItem != nil, library.effects(for:active) {
            load(autoplay:playing)
        } else { preload() }
        if playing && stream.currentItem != nil { stream.rate = active?.source == .radio ? 1 : library.rate }
        save()
    }

    func toggle() {
        if playing || buffering { pause() } else { run() }
    }

    func run() {
        guard active != nil else { return }
        if let music, musicPrepared {
            guard !playing else { return }
            buffering = true
            stalledSince = Date()
            music.play()
            startTimer()
            return
        }
        if active?.source == .music && buffering { return }
        if stream.currentItem == nil && deck == nil {
            if let active { refreshArtwork(active) }
            attempts = 0
            load()
            return
        }
        do {
            try activate()
            if let deck {
                if !deck.engine.isRunning { try deck.engine.start() }
                deck.node.play()
                if let tail, !tail.engine.isRunning { try tail.engine.start() }
                tail?.node.play()
            } else { stream.playImmediately(atRate: active?.source == .radio ? 1 : library.rate) }
            playing = true
            startTimer()
            nowPlaying()
        } catch { self.error = error.localizedDescription }
    }

    func pause() {
        if active?.source == .music && !musicPrepared && buffering { clear() }
        music?.pause()
        stalledSince = nil
        pending?.cancel()
        pending = nil
        stream.pause()
        deck?.node.pause()
        tail?.node.pause()
        timer?.invalidate()
        playing = false
        deck?.engine.pause()
        tail?.engine.pause()
        buffering = false
        nowPlaying()
        save()
    }

    func stop() {
        pause()
        clear()
        try? AVAudioSession.sharedInstance().setActive(false, options:.notifyOthersOnDeactivation)
    }

    private func tick() {
        guard playing || (musicPrepared && buffering), let active else { return }
        let now = Date()
        let elapsed = min(1, now.timeIntervalSince(lastTick))
        lastTick = now
        if let sleep, sleep <= now { self.sleep = nil; pause(); return }
        let seconds: Double
        if let music {
            guard let time = musicTime(music,now:now) else { return }
            seconds = time
        } else {
            seconds = deck?.time ?? stream.currentTime().seconds
            buffering = pending != nil || (deck == nil && !streamIsAdvancing)
        }
        if buffering {
            if stalledSince == nil { stalledSince = now }
            if let since = stalledSince, now.timeIntervalSince(since) > 20 { recoverStream() }
            return
        }
        stalledSince = nil
        if attempts > 0 {
            if recoveredAt == nil { recoveredAt = now }
            if let recoveredAt, now.timeIntervalSince(recoveredAt) > 8 { attempts = 0 }
        }
        if seconds.isFinite && seconds >= 0 { library.position = seconds }
        if let end = abEnd, seconds >= end { seek(abStart ?? 0); return }
        if !counted {
            counted = true
            library.history.removeAll { $0 == active.id }
            library.history.insert(active.id, at:0)
            library.history = Array(library.history.prefix(500))
            library.plays[active.id,default:0] += 1
            save()
        }
        let day = now.formatted(.iso8601.year().month().day())
        library.byDay[day,default:0] += max(0,elapsed)
        if now.timeIntervalSince(lastSave) > 15 { save() }
        if let tail {
            let amount = min(1, Float(seconds / fadeLength))
            deck?.node.volume = amount
            tail.node.volume = 1 - amount
            if amount >= 1 { tail.stop(); self.tail = nil }
        }
        let next = library.index + 1
        updateLine(active,seconds:seconds)
        let remaining = duration - seconds
        if deck != nil, tail == nil, library.loop != 1, library.fade > 0, remaining > 0,
           remaining <= min(library.fade, duration/2), library.queue.indices.contains(next),
           library.files[library.queue[next]] != nil, let target = library.tracks[library.queue[next]],
           library.effects(for:target) { select(next, overlap:remaining) }
    }

    private func updateLine(_ song: Song, seconds: Double) {
        let input = library.lyrics[song.id]
        if input != original {
            original = input
            timed = Music().lyrics(text:input ?? "")
        }
        let current = seconds + UserDefaults.standard.double(forKey:"offset")
        var lower = 0
        var upper = timed.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if Double(timed[middle].ms) <= current * 1000 { lower = middle + 1 }
            else { upper = middle }
        }
        let value = lower > 0 ? timed[lower-1].words : nil
        if value != line {
            line = value
            if UserDefaults.standard.bool(forKey:"lockLyrics") { nowPlaying() }
        }
    }

    private func nowPlaying() {
        if active?.source == .music { return }
        guard let active else { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; return }
        var info: [String:Any] = [MPMediaItemPropertyTitle:active.title, MPMediaItemPropertyArtist:active.artist,
            MPMediaItemPropertyAlbumTitle:active.album, MPNowPlayingInfoPropertyElapsedPlaybackTime:library.position,
            MPNowPlayingInfoPropertyPlaybackRate:playing ? (active.source == .radio ? 1 : library.rate) : 0,
            MPNowPlayingInfoPropertyIsLiveStream:active.source == .radio]
        if UserDefaults.standard.bool(forKey:"lockLyrics"), let line { info[MPMediaItemPropertyAlbumTitle] = line }
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func configureCommands() {
        let center = MPRemoteCommandCenter.shared()
        func bind(_ command: MPRemoteCommand, action: @escaping (Player, MPRemoteCommandEvent) -> Void) {
            command.isEnabled = true
            command.addTarget { [weak self] event in
                DispatchQueue.main.async { if let self { action(self,event) } }
                return .success
            }
        }
        bind(center.playCommand) { player,_ in player.run() }
        bind(center.pauseCommand) { player,_ in player.pause() }
        bind(center.togglePlayPauseCommand) { player,_ in player.toggle() }
        bind(center.nextTrackCommand) { player,_ in player.advance() }
        bind(center.previousTrackCommand) { player,_ in player.previous() }
        bind(center.changePlaybackPositionCommand) { player,event in
            if let position = event as? MPChangePlaybackPositionCommandEvent { player.seek(position.positionTime) }
        }
    }

    @objc private func interrupted(_ event: Notification) {
        guard let raw = event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
        if raw == AVAudioSession.InterruptionType.began.rawValue {
            resume = playing
            pause()
        } else {
            let flags = event.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            if resume && AVAudioSession.InterruptionOptions(rawValue:flags).contains(.shouldResume) { load() }
            resume = false
        }
    }
    @objc private func routeChanged(_ event: Notification) {
        let reason = event.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
        if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { resume = false; pause() }
        else if reason == AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue && playing && deck != nil { load() }
    }
    @objc private func resetAudio() { if playing { load() } else { clear() } }
}
