package io.github.norobb.longcut

import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.Place
import io.github.norobb.longcut.data.AiError
import io.github.norobb.longcut.data.AiException
import io.github.norobb.longcut.data.Like
import io.github.norobb.longcut.data.Wish
import io.github.norobb.longcut.data.fitVia
import io.github.norobb.longcut.data.likesIn
import io.github.norobb.longcut.data.parseWish
import io.github.norobb.longcut.data.understandWay
import io.github.norobb.longcut.ui.welcome.alongWay
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test

class WayWishTest {
    @Test fun simpleWishesInTheTenLanguages() {
        mapOf(
            "en" to "I'd rather walk along the coast", "de" to "Ich möchte lieber am Meer entlanglaufen", "ca" to "Millor vora la platja",
            "es" to "Prefiero ir junto al mar", "fr" to "Plutôt le long de la mer", "it" to "Meglio sul lungomare", "nl" to "Liever langs de zee",
            "pl" to "Wolę iść wzdłuż morza", "pt" to "Prefiro ir no passeio junto ao mar", "tr" to "Deniz kenarından yürümek istiyorum",
        ).forEach { (lang, words) -> assertEquals(words, setOf(Like.SEA), likesIn(words, lang)) }
        assertEquals(setOf(Like.GREEN, Like.SHADE), likesIn("durch den Wald, im Schatten", "de"))
        assertEquals(setOf(Like.HISTORIC, Like.VIEW), likesIn("through the old town with a view", "en"))
        assertEquals(setOf(Like.GREEN), likesIn("meer groen graag", "nl"))
        assertEquals(setOf(Like.QUIET), likesIn("lieber ohne Verkehr", "de"))
        assertEquals(setOf(Like.QUIET), likesIn("por favor sin coches", "es"))
    }

    @Test fun whatIsRefusedIsNotWished() {
        listOf(
            "nicht am Meer", "bitte nicht am Meer entlang", "not by the sea", "I don't want the beach", "sin playa", "pas au bord de la mer",
            "denizden uzak", "weg vom Meer", "hello", "I want to see it", "natürlich schnell",
        ).forEach { assertEquals(it, emptySet<Like>(), likesIn(it, "en")) }
        assertEquals(setOf(Like.SEA), likesIn("am Meer ohne Treppen", "de"))
        assertEquals(emptySet<Like>(), likesIn("am Meer will ich nicht entlang", "de"))
        assertEquals(setOf(Like.SEA), likesIn("nicht durch die Stadt, sondern am Meer", "de"))
        assertEquals(setOf(Like.SEA), likesIn("no por la ciudad sino por la playa", "es"))
    }

    @Test fun placesAlongTheWayInOrder() = runBlocking {
        val line = listOf(listOf(38.0, 0.0), listOf(38.0, 0.08))
        fun place(name: String, lat: Double, lon: Double) = Place(name, name, "beach", at = listOf(lat, lon))
        // Too far off, right at the start, behind it, without a name: all left out.
        val beaches = listOf(place("Late", 38.002, 0.06), place("Early", 37.998, 0.02), place("Far", 38.1, 0.04), place("Door", 38.0, 0.0005), place("Behind", 38.0, -0.005), place("", 38.0, 0.04))
        val found = alongWay(line, 0, 0) { r -> assertEquals(4, r.bbox?.size); if (r.cat == "beach") beaches else emptyList() }
        assertEquals(listOf("Early", "Late"), found.map { it.name })
    }

    @Test fun stopsAreOrderedAndDetoursDropped() {
        val line = listOf(listOf(38.0, 0.0), listOf(38.0, 0.1))
        fun stop(name: String, lat: Double, lon: Double) = Hit(name, at = listOf(lat, lon))
        val got = fitVia(line, listOf(stop("B", 38.01, 0.07), stop("Far", 38.2, 0.05), stop("A", 38.01, 0.03)))
        assertEquals(listOf("A", "B"), got.map { it.name })
    }

    @Test fun wayAnswersTakeTenStops() {
        val answer = """{"profile":"unknown","minutes":0,"destination":"","likes":["sea"],"via":[1,2,3,4,5,6,7]}"""
        assertThrows(AiException::class.java) { parseWish(answer, 9) }
        assertEquals(7, parseWish(answer, 9, 10).via.size)
    }

    @Test fun fallsBackToTheSimpleWords() = runBlocking {
        val broken: suspend () -> Wish = { throw AiException(AiError.NET) }
        assertEquals(setOf(Like.SEA), understandWay("am Meer", "de", broken)?.likes)
        assertEquals(setOf(Like.SEA), understandWay("am Meer", "de", null)?.likes)
        assertNull(understandWay("überrasch mich", "de", null))
        assertThrows(AiException::class.java) { runBlocking { understandWay("überrasch mich", "de", broken) } }
        Unit
    }
}
