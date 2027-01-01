# Verification record

## Track playback in 1.3.0 beta 22

[Device package build](https://github.com/ma7a1213/1-wave-ios/actions/runs/53133943649/job/164536461346) · [Simulator](https://github.com/ma7a1213/1-wave-ios/actions/runs/53133943649/job/164536461375) · [Metadata results](Verification/MatchReport.md) · [How to play](CATALOG.md)

Build 5 from `5fca73b` passed the shared core tests and the unsigned ARM64 iPhoneOS package checks on macOS and Windows. The IPA targets iOS 16 or later and contains the Music permission description, application queue player, Apple lookup, Deezer widget and YouTube IFrame API controls. The two short JavaScript commands were checked in the compiled ARM64 move instructions. The IDs of the test song were absent from the release binary.

* Size 4,119,463 bytes
* SHA-256 `39176d41219b5cf4ff309be67e641f3a674c6e5d71852c5fbf50f8dcaf7ffaba`

The external metadata check matched 21 of 25 searches including the original 82-second MONTAGEM PERIGOSA by KVRXD. This establishes catalog identity only. Physical iPhone re-signing, Music library access, subscriber playback and Deezer preview playback have not been verified.


## YouTube integration in 1.2.0 beta 21

[Public IPA](https://github.com/ma7a1213/1-wave-ios/releases/download/ios-1.2.0-beta.21/1-Wave-iOS.ipa) · [Device build](https://github.com/ma7a1213/1-wave-ios/actions/runs/53132213682/job/164531116184) · [Beta 20 simulator logs](https://github.com/ma7a1213/1-wave-ios/actions/runs/53128400306/job/164519129103) · [How to search](CATALOG.md)

The device build from `ab86662` passed the macOS and Windows package checks for unsigned ARM64 iPhoneOS, iOS 16 or later, build 4. Both published assets matched the local files on unauthenticated download. The app contains the Safari Services, YouTube site, embed and public API routes. The test video ID is absent from the release executable.

* Size 4,050,825 bytes
* SHA-256 `12b05f51d1fca16c880364be314e383bc459bd1b1005925fad4b6234c4249662`

The two official search pages, IFrame API script and spoken clip embed page returned HTTP 200 in a direct HTTPS check. The search pages are controlled by YouTube. Their availability and sign-in requirements can vary. A reachable page alone does not demonstrate playback.

### Playback test and limits

The full simulator run on beta 20 passed 13 XCTest cases, including URL encoding, host validation, playlist routing, re-signing origin, search filters and key handling. The live search and navigation UI tests passed. The [search capture](Verification/YouTubeSearch.png) shows both official search buttons. It does not verify a signed-in search or song playback.

**The YouTube playback test failed.** The simulator opened the visible IFrame player with a spoken clip and received the ready event. After the tap, [YouTube required sign-in](Verification/YouTubeSignIn.png) to confirm the request came from a person. No playing event was received. The site controls verification. Use **Watch on YouTube** to open the official watch page inside 1-Wave and complete any sign-in there. The browser and the embedded player have separate sessions. The app does not import session cookies.

Beta 21 corrects the message below the player for this case. The screenshot shows beta 20's misleading attribution to the video owner. The only application source change between the two builds was the error text. The device artifact was rebuilt without repeating the automated YouTube request after the sign-in challenge.

The independent public-domain Archive stream test passed again with 220,500 non-silent frames decoded. Saved position increased from 40 to 100 seconds during the separate background check. Those observations apply exclusively to native Archive playback. No YouTube API credential, provider login or physical iPhone was available for testing.

## Live catalog update 1.1.0

The [device build](https://github.com/ma7a1213/1-wave-ios/actions/runs/53018207780/job/164164563194) compiled revision `72f35c261fd141a11604d1e75fd67652272e30a1` with Xcode 26.6. Both the macOS package step and a Windows check of the downloaded artifact passed. The 4,010,212-byte unsigned device IPA contains a platform-2 ARM64 Mach-O, device family 1, iOS 16 minimum, audio background mode and 41 fonts identical to upstream. There is no signing load command, embedded profile, arbitrary-loads ATS exception, test query file or test recording identifier in the release app.

SHA-256 `88991af25d1e5a58ddca55f31a3a21cad2d610bdb0dc846d9379602806b641d9`

### Independent requests and regression checks

* A live Archive request for etree concerts with the old `mediatype:audio` filter matched zero items. The corresponding `mediatype:etree` query matched 264,378 at test time. Archive varies as recordings are added and removed.
* The same Deezer client route returned ten chart rows and zero editorial releases. Current releases on Home can also come from Archive. Refresh checks request the feed twice. Observing two successful responses does not establish that a new album was published during that interval.
* Commons returned 40 file entries on one request and a busy error on another. Four Radio Browser mirrors returned 200 station metadata rows each, with 138 or 139 HTTPS streams. The nl1 hostname failed to resolve in the local check. Station listing is independent of broadcaster playback.
* A separate HTTPS protocol check used the [official Navidrome public demo](https://www.navidrome.org/demo/), version 0.66.0. Ping, getAlbumList2, search3 and getPlaylists succeeded with the same Subsonic token scheme, returning 10 albums, 12 matches for “love” and 90 playlists. This test did not play audio or use a personal account.
* YouTube Data API access without credentials returned HTTP 403. No API key was available. YouTube playback, commercial provider accounts, third-party embedding policies and actual KSign installation remain unverified. No protected stream was requested for testing.

### iPhone 17 Pro simulator

The [simulator log for the packaged revision](https://github.com/ma7a1213/1-wave-ios/actions/runs/53018207780/job/164164562832) recorded 12 passing XCTest cases. The tab and relaunch test and the live search UI test passed. One UI assertion failed during background testing, described below.

| Check | Observation |
|---|---|
| Catalog | [24 queries compared](COMPARISON.md) with the original Android target. Top IDs, titles, artists and album names matched for all 24 on Deezer. The iOS search field test entered “Adele Hello” and read row `catalog-track/1174604652` labeled “Hello, Adele”. |
| Detail | The client returned ten artists, ten albums, ten playlists, ten related artists and ten chart results. It retrieved album tracks, decoded a 500-point cover and changed search pages. |
| Refresh and discovery | 40 concerts, 40 open recordings, 40 new Archive releases, 40 again on refresh, 32 Commons tracks and 139 HTTPS radio results. Regional Deezer releases remained empty. |
| Lyrics | The public-domain Sousa title returned 801 characters. This checks lookup separately from the instrumental recording. |
| Playback | AVQueuePlayer played the [1901 public-domain recording](https://archive.org/details/loc-jukebox-5261-the-stars-and-stripes-forever). Elapsed time reached 4.221 s with a ready item, positive rate and playing state. Pause and resume passed. Decoding the same remote MP3 independently yielded 220,500 frames at 44.1 kHz with a 0.989685 peak from 3,096,714 bytes. No speaker output was measured. |
| Recovery | Calling the production recovery handler stopped and reloaded the live stream. Time advanced from 4.221 to 5.458 seconds. A real network outage or route change was not induced. |
| Background | Elapsed time advanced from 5 to 18 seconds across pressing Home and returning. The immediate application-state assertion after pressing Home failed. The result alone cannot establish playback while backgrounded. |

The [separate verification run](https://github.com/ma7a1213/1-wave-ios/actions/runs/53020213318) uses the same application sources, resources, project specification and Kotlin core. It replaces the immediate state assertion with a host-side check that reads saved playback time twice while Settings is in front. The simulator passes a public-domain item ID only through a debug-only launch environment. The release contains no test launch path.

The [Android search panel](Verification/AndroidSearch.png) opens over Home with a bottom field and shortcuts. The [iPhone results](Verification/iPhoneSearch.png) use the existing full-page search and provider selector. The [iPhone playback screen](Verification/iPhonePlayback.png) shows the public test file at 0:19. When track tags are missing, this view can display the filename. The captures show different view states and do not establish visual parity.

The [background check](https://github.com/ma7a1213/1-wave-ios/actions/runs/53020213318/job/164171300939) passed. The simulator launched Settings and the position saved by 1-Wave advanced from 40 to 100 seconds before the test brought it back to the foreground. The log recorded `BACKGROUND_SAVED|40|100`. All 12 XCTest cases passed again, including live streaming, recovery and decoding. Two XCUITests timed out obtaining UI snapshots on this run. Both had passed on the packaged revision. Neither combined run was fully green.

The original [Android target comparison](https://github.com/ma7a1213/1-wave-ios/actions/runs/53019476207/job/164168830656) passed. The [additional Android emulator attempt](https://github.com/ma7a1213/1-wave-ios/actions/runs/53024755026/job/164186378590) could not read the UI consistently. The 24 matches in the comparison table refer exclusively to the shared Deezer metadata path. A 24-query visual comparison of the original YouTube Music results remains unverified.

The [published prerelease](https://github.com/ma7a1213/1-wave-ios/releases/tag/ios-1.1.0-beta.17) was downloaded without authentication. Its IPA and checksum matched the two verified workflow files byte for byte.

## Historical checks for version 1.0

The [initial native build](https://github.com/ma7a1213/1-wave-ios/actions/runs/53004208820) used Xcode 26.6. Two Kotlin test cases covered timestamp parsing, offsets, preset values and Creative Commons URLs. Three XCTest cases passed for library serialization and matching, Subsonic request construction and the packaged radio directory. One XCUITest opened each initial tab and relaunched the app. The initial device IPA passed the package verifier on macOS and Windows. Archive search separately returned title, identifier and creator metadata. Radio Browser returned ten rows and seven HTTPS addresses in a small directory request. Commons returned a busy error twice. These checks requested metadata only. The Windows verifier also rejected edited in-memory copies with the Intel CPU type and the iOS Simulator build platform.

## Community device build

[Run 53007100791](https://github.com/ma7a1213/1-wave-ios/actions/runs/53007100791) built commit `bc0e8b6fd7d5ea98fac768209b38d2fe7fa0f9f4` with Xcode 26.6. The build host was Intel. The downloaded app passed the independent Windows package check.

| Check | Observed |
|---|---|
| Package | 3,842,888 bytes, valid ZIP, Payload/OneWave.app |
| SHA-256 | `139a8c56b7a11ce78018fd862d3ac9875d080a103f4c03138efee3dddc748a16` |
| Mach-O | ARM64 executable, LC_BUILD_VERSION platform 2 for iPhoneOS, minimum iOS 16.0 |
| Bundle | org.onewave.community.ios, device family 1, audio background mode |
| Dependencies | 38 system and Swift load commands. WaveCore linked statically |
| Signing | Unsigned. No LC_CODE_SIGNATURE, code resources or embedded provisioning profile |
| Resources | Compiled icons, GPL, component notices, nine font notices, 41 font files matching upstream, 7,707 directory entries |

## Simulator and release results

The original combined build reached its simulator timeout after the device package had been verified and uploaded. [The separate simulator rerun](https://github.com/ma7a1213/1-wave-ios/actions/runs/53011070149) compiled the tests first and passed the XCTest and XCUITest step. Git comparison confirmed identical app, Info.plist, shared Kotlin, Gradle module, XcodeGen spec and test sources between the packaged revision and the rerun.

The six XCTest cases cover library serialization, exact playlist matching, repeated backup restore, CSV quoting, Subsonic request construction, HTTPS filtering, local silent WAV import and playback state, favorites, seeking, transport changes, lossless bypass, EQ validation and the bundled station list. XCUITest selects Library, Explore, Search and Home, then terminates and relaunches the app. Tests use a silent audio fixture. They cannot establish audible fidelity.

The [public beta](https://github.com/ma7a1213/1-wave-ios/releases/tag/ios-1.0.0-beta.9) points to the device build commit. The downloaded IPA and checksum matched the local files byte for byte over unauthenticated HTTPS.

## Visual comparison

The iPhone 17 Pro simulator produced four screenshots in the [test run](https://github.com/ma7a1213/1-wave-ios/actions/runs/53011070149). Six XCTest cases and one XCUITest passed with zero failures. Compared with the original [Android Home](../docs/images/11780_0_owp4.jpg) and [Search](../docs/images/11782_1_2k96.jpg), the iPhone build retains the logo, greeting, three shortcuts, cover shelves and floating four-item navigation. Its background is pinker, its greeting lighter, and search uses a full page with a top field. The empty library omits the currently playing card, history and artist rows. The captured Home loaded Archive metadata and covers. These captures do not cover an active player, lyrics, Studio, every appearance mode or motion.

![Home, Library, Search and Explore on iPhone 17 Pro Simulator](Simulator.jpg)

## Remaining hardware and service checks

| Area | Required observation | Status |
|---|---|---|
| Signing | Re-sign using KSign, AltStore, SideStore or Sideloadly, install, launch offline, then upgrade in place | Physical iPhone required |
| Background | Play while locked for 15 minutes, test seek, play, pause, remote next and previous | Physical iPhone required |
| Routes | Switch speaker, wired, AirPods, Bluetooth, AirPlay and USB DAC. Check route disconnect pause, output format and reconnection | Hardware required |
| Interruptions | Phone call, Siri, alarms, app switching, audio services reset, resume and sleep timer | Hardware required |
| Online | Test authorization, remote lyrics, streaming and downloads on an authorized Subsonic server. Test live radio and licensed sources, cellular loss, repeated retries and authentication failure | End-to-end pending |
| Offline | Test FLAC, ALAC, AAC, MP3 and WAV, interrupted transfers, progress, cancellation, retry, deletion and launch in airplane mode | Full codec and transfer matrix pending |
| Audio quality | Measure consecutive-track gap, fade gain, clipping, speed, pitch, EQ and output sample rate | Pending measurement |
| Accessibility and performance | VoiceOver, Dynamic Type, rotation, Reduce Motion, iOS 16 and current iOS, low memory, large library, Instruments energy and leaks | Pending device profiling |

All release builds are unsigned. The verifier checks the zip, device platform, bundle metadata, icon assets, audio mode and ARM64 executable. Re-signing compatibility and certificate validity must be tested independently.
