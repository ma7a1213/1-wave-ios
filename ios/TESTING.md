# Verification record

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
