package com.biberon.biberon_ananas

import com.biberon.biberon_ananas.AnnouncementVolume.Ambience
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AnnouncementVolumeTest {
    private val night = 2 // 2 h du matin
    private val day = 15 // 15 h

    @Test
    fun `classe le bruit en quatre ambiances`() {
        assertEquals(Ambience.CALM, AnnouncementVolume.ambienceFor(30.0))
        assertEquals(Ambience.CALM, AnnouncementVolume.ambienceFor(39.9))
        assertEquals(Ambience.NORMAL, AnnouncementVolume.ambienceFor(40.0))
        assertEquals(Ambience.NOISY, AnnouncementVolume.ambienceFor(60.0))
        assertEquals(Ambience.VERY_NOISY, AnnouncementVolume.ambienceFor(75.0))
    }

    @Test
    fun `nuit silencieuse - volume bas, bien en dessous de l'ancien 40 pourcent`() {
        assertEquals(0.15, AnnouncementVolume.ratio(30.0, night), 1e-9)
    }

    @Test
    fun `nuit avec tire-lait tout pres - volume plus haut pour couvrir le bruit, jamais plus de 40 pourcent`() {
        assertEquals(0.30, AnnouncementVolume.ratio(60.0, night), 1e-9)
        assertEquals(0.40, AnnouncementVolume.ratio(90.0, night), 1e-9)
    }

    @Test
    fun `journee - le volume suit le bruit`() {
        assertEquals(0.20, AnnouncementVolume.ratio(35.0, day), 1e-9)
        assertEquals(0.35, AnnouncementVolume.ratio(50.0, day), 1e-9)
        assertEquals(0.50, AnnouncementVolume.ratio(62.0, day), 1e-9)
        assertEquals(0.70, AnnouncementVolume.ratio(78.0, day), 1e-9)
    }

    @Test
    fun `sans micro - volume d'une ambiance normale`() {
        assertEquals(0.20, AnnouncementVolume.ratio(null, night), 1e-9)
        assertEquals(0.35, AnnouncementVolume.ratio(null, day), 1e-9)
    }

    @Test
    fun `heures de nuit de 23 h a 7 h`() {
        assertTrue(AnnouncementVolume.isQuietHours(23))
        assertTrue(AnnouncementVolume.isQuietHours(0))
        assertTrue(AnnouncementVolume.isQuietHours(6))
        assertEquals(false, AnnouncementVolume.isQuietHours(7))
        assertEquals(false, AnnouncementVolume.isQuietHours(22))
    }

    @Test
    fun `le volume est arrondi au cran le plus proche et jamais muet`() {
        // Téléphone à 7 crans (Pixel) et à 15 crans (Samsung).
        assertEquals(1, AnnouncementVolume.streamIndex(0.15, 7))
        assertEquals(2, AnnouncementVolume.streamIndex(0.15, 15))
        assertEquals(2, AnnouncementVolume.streamIndex(0.35, 7))
        assertEquals(5, AnnouncementVolume.streamIndex(0.35, 15))
        assertEquals(5, AnnouncementVolume.streamIndex(0.70, 7))
        assertEquals(1, AnnouncementVolume.streamIndex(0.01, 7))
        assertEquals(7, AnnouncementVolume.streamIndex(1.5, 7))
    }

    @Test
    fun `chaque ambiance est plus forte que la precedente, et la nuit plus douce que le jour`() {
        val values = Ambience.values()
        for (i in 1 until values.size) {
            assertTrue(values[i].dayRatio > values[i - 1].dayRatio)
            assertTrue(values[i].nightRatio > values[i - 1].nightRatio)
        }
        values.forEach { assertTrue(it.nightRatio <= it.dayRatio) }
    }
}
