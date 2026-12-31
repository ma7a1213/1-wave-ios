class Music {
    fun licence(url: String): String? = Licences.name(url)
    fun presets(): List<String> = Presets.equaliser.keys.toList()
    fun gain(preset: String, band: Int): Float = Presets.equaliser[preset]?.getOrNull(band) ?: 0f

    private val stamp = Regex("""\[(\d{1,3}):([0-5]\d)(?:[.:](\d{1,3}))?]""")
    fun lyrics(text: String): List<Verse> {
        val offset = Regex("""(?i)\[offset:([+-]?\d+)]""").find(text)
            ?.groupValues?.get(1)?.toLongOrNull()?.coerceIn(-60000, 60000) ?: 0
        val result = mutableListOf<Verse>()
        for (line in text.lineSequence().take(5000)) {
            if (line.length > 4096) continue
            val words = line.replace(stamp, "").trim()
            if (words.isEmpty()) continue
            for (match in stamp.findAll(line).take(32)) {
                val (m, s, f) = match.destructured
                val ms = m.toLong() * 60000 + s.toLong() * 1000 + f.padEnd(3, '0').toLong()
                result.add(Verse((ms - offset).coerceAtLeast(0), words))
            }
        }
        return result.sortedBy { it.ms }
    }
}
class Verse(val ms: Long, val words: String)
