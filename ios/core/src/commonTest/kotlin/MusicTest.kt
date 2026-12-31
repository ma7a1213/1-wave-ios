import kotlin.test.*

class MusicTest {
    private val music = Music()

    @Test fun timestamps() {
        val lines = music.lyrics("[offset:20]\n[01:10.01][00:02.5]Line\n[00:80]Invalid")
        assertEquals(listOf(2480L, 69990L), lines.map { it.ms })
        assertEquals("Line", lines.first().words)
    }

    @Test fun licenceAndPresets() {
        assertEquals("CC BY 4.0", music.licence("https://creativecommons.org/licenses/by/4.0/"))
        assertNull(music.licence("https://example.com/by"))
        assertEquals(6f, music.gain("Bass", 0))
    }
}
