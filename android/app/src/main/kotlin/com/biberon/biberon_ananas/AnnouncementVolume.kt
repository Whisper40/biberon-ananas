package com.biberon.biberon_ananas

import kotlin.math.roundToInt

/**
 * Choix du volume des annonces du tirage guidé à partir du bruit ambiant.
 * Aucune dépendance Android : la règle est testée telle quelle.
 *
 * Objectif : entendre l'annonce sans qu'elle soit désagréable. On reste donc
 * bas dans une pièce calme, et on ne monte que si le bruit risque de la couvrir.
 */
object AnnouncementVolume {
    enum class Ambience(val label: String, val dayRatio: Double, val nightRatio: Double) {
        CALM("calme", 0.20, 0.15),
        NORMAL("normale", 0.35, 0.20),
        NOISY("bruyante", 0.50, 0.30),
        VERY_NOISY("très bruyante", 0.70, 0.40),
    }

    /** Chambre ou salon silencieux. */
    const val CALM_BELOW_DB = 40.0

    /** Conversation calme, tire-lait loin du téléphone. */
    const val NORMAL_BELOW_DB = 55.0

    /** Télévision, conversation animée, tire-lait tout près. Au-delà : aspirateur, cris. */
    const val NOISY_BELOW_DB = 70.0

    /** Sans mesure possible (micro refusé) : volume d'une ambiance normale. */
    const val FALLBACK_DAY_RATIO = 0.35
    const val FALLBACK_NIGHT_RATIO = 0.20

    fun ambienceFor(decibels: Double): Ambience = when {
        decibels < CALM_BELOW_DB -> Ambience.CALM
        decibels < NORMAL_BELOW_DB -> Ambience.NORMAL
        decibels < NOISY_BELOW_DB -> Ambience.NOISY
        else -> Ambience.VERY_NOISY
    }

    /** Entre 23 h et 7 h, les volumes de nuit (plus bas) s'appliquent. */
    fun isQuietHours(hour: Int): Boolean = hour >= 23 || hour < 7

    /** Part du volume maximal du réveil à utiliser ; [decibels] null = pas de mesure. */
    fun ratio(decibels: Double?, hour: Int): Double {
        val night = isQuietHours(hour)
        if (decibels == null) return if (night) FALLBACK_NIGHT_RATIO else FALLBACK_DAY_RATIO
        val ambience = ambienceFor(decibels)
        return if (night) ambience.nightRatio else ambience.dayRatio
    }

    /**
     * Cran du volume du réveil : arrondi au plus proche (un téléphone n'a que 7
     * à 15 crans), jamais 0 pour que l'annonce reste audible.
     */
    fun streamIndex(ratio: Double, maxIndex: Int): Int =
        (ratio * maxIndex).roundToInt().coerceIn(1, maxIndex.coerceAtLeast(1))
}
