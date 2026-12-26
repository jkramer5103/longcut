package io.github.norobb.longcut.car

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element

/** What Android Auto reads before any code runs; a missing line hides the app without any error. */
class CarManifestTest {
    private val main = File("src/main")
    private fun xml(path: String) = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File(main, path)).documentElement
    private fun Element.all(tag: String) = getElementsByTagName(tag).let { l -> List(l.length) { l.item(it) as Element } }
    private val Element.name get() = getAttribute("android:name")

    private val manifest = xml("AndroidManifest.xml")
    private val meta = manifest.all("meta-data").associateBy { it.name }

    private fun filters(component: String, tag: String) = manifest.all(tag).single { it.name == component }.all("intent-filter")
    private fun Element.names(tag: String) = all(tag).map { it.name }.toSet()

    @Test fun `android auto finds the app`() {
        assertEquals("@xml/automotive_app_desc", meta.getValue("com.google.android.gms.car.application").getAttribute("android:resource"))
        assertEquals(listOf("template"), xml("res/xml/automotive_app_desc.xml").all("uses").map { it.getAttribute("name") })
        assertEquals("2", meta.getValue("androidx.car.app.minCarApiLevel").getAttribute("android:value"))
        val permissions = manifest.names("uses-permission")
        assertTrue(permissions.containsAll(listOf("androidx.car.app.NAVIGATION_TEMPLATES", "androidx.car.app.ACCESS_SURFACE")))
    }

    @Test fun `it is a navigation app with a cluster`() {
        val filter = filters(".car.LongcutCarService", "service").single()
        assertEquals(setOf("androidx.car.app.CarAppService"), filter.names("action"))
        assertEquals(setOf("androidx.car.app.category.NAVIGATION", "androidx.car.app.category.FEATURE_CLUSTER"), filter.names("category"))
    }

    @Test fun `others can ask it to navigate`() {
        val filter = filters(".MainActivity", "activity").single { "androidx.car.app.action.NAVIGATE" in it.names("action") }
        assertTrue("android.intent.category.DEFAULT" in filter.names("category"))
        assertEquals(listOf("geo"), filter.all("data").map { it.getAttribute("android:scheme") })
    }
}
