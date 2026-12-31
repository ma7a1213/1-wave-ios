package app.bbmplay

import app.bbmplay.data.*
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.Test
import java.io.File

// Run inside the original desktop target so the actual Kotlin importer parses each public detail response.
class CatalogReference {
    @Test fun compare() = runBlocking {
        var matches = 0
        val queries = File("../ios/Tests/Queries.txt").readLines().filter { it.isNotBlank() }
        for (query in queries) {
            try {
                val rows = Net.json("https://api.deezer.com/search?q=" + Net.enc(query) + "&limit=10").get("data").list
                val first = rows.first()
                val id = first["id"].str!!
                val song = Import.read("https://www.deezer.com/track/$id").wanted.first()
                val album = first.at("album", "title").str
                println("REFERENCE|$query|$id|${song.title}|${song.artist}|$album")
                matches++
            } catch (e: Exception) {
                println("REFERENCE_ERROR|$query|${e.message}")
            }
            delay(600)
        }
        check(matches >= 20) { "Only $matches public details resolved" }
    }
}
