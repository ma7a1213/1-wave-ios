# Catalog matching check for 1.3

These are live metadata results from the US storefront. The check queried Deezer search and Apple's iTunes Search API with the same parameters and matching rules as MusicLookup. It used the first Deezer result for each of the 24 search queries in the test suite, plus the specifically requested original version of MONTAGEM PERIGOSA. Apple results were filtered by song kind, normalized title, artist credit and duration within two seconds. The diagnostic ran outside the device. No audio URLs were requested, no account was connected and the table is excluded from the application.

21 of 25 searches matched. The four remaining searches included a radio edit with no corresponding result, a duration difference of 2.345 seconds on Believer, a Creep search dominated by alternate versions, and Yesterday with a different remaster year. Search ordering and availability vary by time and storefront.

| Query | Deezer ID | Artist | Deezer title | Seconds | Apple store ID |
|---|---:|---|---|---:|---:|
| KVRXD MONTAGEM PERIGOSA | 3563558041 | KVRXD | MONTAGEM PERIGOSA | 82 | 1873717353 |
| Adele Hello | 138545995 | Adele | Hello | 295 | 1544494392 |
| Queen Bohemian Rhapsody | 4091937401 | Queen | Bohemian Rhapsody | 354 | 6781024437 |
| Coldplay Yellow | 3128096 | Coldplay | Yellow | 266 | 695721392 |
| Daft Punk Get Lucky | 66609426 | Daft Punk | Get Lucky (Radio Edit - feat. Pharrell Williams and Nile Rodgers) | 248 | no match |
| The Weeknd Blinding Lights | 908604612 | The Weeknd | Blinding Lights | 200 | 1499378607 |
| ABBA Dancing Queen | 884025 | ABBA | Dancing Queen | 231 | 1422648513 |
| Ed Sheeran Shape of You | 142986204 | Ed Sheeran | Shape of You | 233 | 1193701392 |
| Imagine Dragons Believer | 528330441 | Imagine Dragons | Believer | 202 | no match |
| Adele Rolling in the Deep | 8086126 | Adele | Rolling in the Deep | 228 | 1544491233 |
| Coldplay Viva La Vida | 3157972 | Coldplay | Viva La Vida | 242 | 1122773680 |
| Queen Under Pressure | 4091932171 | Queen | Under Pressure (feat. David Bowie) | 247 | 6781024200 |
| Michael Jackson Billie Jean | 4603408 | Michael Jackson | Billie Jean | 293 | 269573364 |
| Nirvana Smells Like Teen Spirit | 529900471 | Nirvana | Smells Like Teen Spirit | 301 | 1440783625 |
| Dua Lipa Levitating | 1124841682 | Dua Lipa | Levitating | 203 | 1538003843 |
| Billie Eilish Bad Guy | 655095912 | Billie Eilish | bad guy | 194 | 1450695739 |
| Taylor Swift Anti-Hero | 1976903157 | Taylor Swift | Anti-Hero | 200 | 1649434293 |
| Radiohead Creep | 138547415 | Radiohead | Creep | 238 | no match |
| Oasis Wonderwall | 15596500 | Oasis | Wonderwall | 258 | 1517447333 |
| Bruno Mars Grenade | 8011849 | Bruno Mars | Grenade | 222 | 576655094 |
| Beyonce Halo | 4311360 | Beyoncé | Halo | 262 | 296016893 |
| The Beatles Yesterday | 116348612 | The Beatles | Yesterday (Remastered 2015) | 123 | no match |
| Elton John Rocket Man | 1144863 | Elton John | Rocket Man (I Think It's Going To Be A Long, Long Time) | 283 | 1452863700 |
| Sia Chandelier | 79587580 | Sia | Chandelier | 216 | 882945383 |
| Linkin Park Numb | 677232 | Linkin Park | Numb | 187 | 590423552 |
