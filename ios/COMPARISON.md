# Live catalog comparison

The [reference job](https://github.com/ma7a1213/1-wave-ios/actions/runs/53019476207/job/164168830656) ran the original Android unit-test target’s networking and importer code with the [comparison harness](Comparison/CatalogReference.kt). The [iOS simulator job](https://github.com/ma7a1213/1-wave-ios/actions/runs/53018207780/job/164164562832) ran [LiveCatalogTests](Tests/LiveCatalogTests.swift). No songs were bundled with the release. Both clients made independent requests. Provider rankings vary by region and time.

The reference harness uses the original Kotlin Net.json for the Deezer search, then Import.read for the returned track ID. Android normally uses Deezer for link import and YouTube Music for primary discovery. This comparison measures Deezer data consistency. It cannot establish YouTube Music ranking, rights or playback parity.

Both clients queried the same 24 titles. The reference resolved 24 and iOS resolved 24. First-result matches totaled **24 IDs, 24 titles, 24 artists and 24 albums**. An arrow shows a difference from reference to iOS.

| Search | Track ID | Title | Artist | Album |
|---|---|---|---|---|
| Adele Hello | 1174604652 | Hello | Adele | Hello |
| Queen Bohemian Rhapsody | 4091937401 | Bohemian Rhapsody | Queen | A Night At The Opera |
| Coldplay Yellow | 3128096 | Yellow | Coldplay | Parachutes |
| Daft Punk Get Lucky | 66609426 | Get Lucky (Radio Edit - feat. Pharrell Williams and Nile Rodgers) | Daft Punk | Get Lucky (Radio Edit - feat. Pharrell Williams and Nile Rodgers) |
| The Weeknd Blinding Lights | 908604612 | Blinding Lights | The Weeknd | After Hours |
| ABBA Dancing Queen | 884025 | Dancing Queen | ABBA | ABBA Gold |
| Ed Sheeran Shape of You | 139470659 | Shape of You | Ed Sheeran | Shape of You |
| Imagine Dragons Believer | 528330441 | Believer | Imagine Dragons | Evolve |
| Adele Rolling in the Deep | 1174602992 | Rolling in the Deep | Adele | 21 |
| Coldplay Viva La Vida | 3157972 | Viva La Vida | Coldplay | Viva La Vida or Death and All His Friends |
| Queen Under Pressure | 4091932171 | Under Pressure (feat. David Bowie) | Queen | Hot Space (Deluxe Edition) |
| Michael Jackson Billie Jean | 4603408 | Billie Jean | Michael Jackson | Michael Jackson's This Is It |
| Nirvana Smells Like Teen Spirit | 13693497 | Smells Like Teen Spirit | Nirvana | Nevermind (Deluxe Edition) |
| Dua Lipa Levitating | 1124841682 | Levitating | Dua Lipa | Future Nostalgia |
| Billie Eilish Bad Guy | 655095912 | bad guy | Billie Eilish | WHEN WE ALL FALL ASLEEP, WHERE DO WE GO? |
| Taylor Swift Anti-Hero | 1976903157 | Anti-Hero | Taylor Swift | Midnights |
| Radiohead Creep | 138547415 | Creep | Radiohead | Pablo Honey |
| Oasis Wonderwall | 985745702 | Wonderwall | Oasis | (What's The Story) Morning Glory? |
| Bruno Mars Grenade | 14616013 | Grenade | Bruno Mars | The Grenade Sessions |
| Beyonce Halo | 2485108 | Halo | Beyoncé | I AM...SASHA FIERCE |
| The Beatles Yesterday | 116348612 | Yesterday (Remastered 2015) | The Beatles | 1 (Remastered 2015) |
| Elton John Rocket Man | 1144863 | Rocket Man (I Think It's Going To Be A Long, Long Time) | Elton John | Honky Chateau |
| Sia Chandelier | 99625792 | Chandelier | Sia | 1000 Forms Of Fear (Deluxe Version) |
| Linkin Park Numb | 14629005 | Numb | Linkin Park | Meteora |

## Reproduce the Android comparison

The successful [Android comparison workflow](https://github.com/ma7a1213/1-wave-ios/blob/b97fc59/.github/workflows/android-catalog.yml) staged the harness in a disposable checkout. With the Android SDK and JDK 21 installed, run these commands from the root of a fresh checkout at that revision.

```sh
mkdir -p android/src/test/kotlin
cp ios/Comparison/CatalogReference.kt android/src/test/kotlin/
bash gradlew --no-daemon --max-workers=2 -Pabi=x86_64 :android:testPhoneDebugUnitTest --tests app.bbmplay.CatalogReference
```
