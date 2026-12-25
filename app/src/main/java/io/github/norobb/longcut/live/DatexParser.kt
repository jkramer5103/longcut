package io.github.norobb.longcut.live

import io.github.norobb.longcut.core.LatLon
import java.io.InputStream
import javax.xml.parsers.SAXParserFactory
import kotlin.math.roundToInt
import org.xml.sax.Attributes
import org.xml.sax.InputSource
import org.xml.sax.SAXException
import org.xml.sax.ext.DefaultHandler2

/** DATEX II als Strom, Meldung für Meldung. SAX, weil es auf dem Gerät und unter JUnit dasselbe ist. */
internal fun parseDatex(input: InputStream, source: String): List<LiveEvent> {
    val handler = DatexHandler(source)
    val parser = SAXParserFactory.newInstance().apply { isNamespaceAware = true }.newSAXParser()
    parser.setProperty("http://xml.org/sax/properties/lexical-handler", handler)
    parser.parse(input, handler)
    // Ein fremdes oder leeres Dokument darf nicht als freie Fahrt gelten.
    if (!handler.datex) throw SAXException("kein DATEX")
    return handler.events
}

private class Record(val id: String, val type: String) {
    val points = mutableListOf<LatLon>()
    var updated: String? = null
    var from: String? = null
    var until: String? = null
    var road: String? = null
    var text: String? = null
    var cause: String? = null
    var management: String? = null
    var delay: Int? = null
    var suspended = false

    fun event(source: String): LiveEvent? {
        if (suspended || points.isEmpty()) return null
        val closed = management == "roadClosed" || management == "carriagewayClosures"
        val kind = when {
            closed -> LiveKind.Closure
            type == "AbnormalTraffic" -> LiveKind.Jam
            type == "Accident" -> LiveKind.Accident
            type == "MaintenanceWorks" || type == "ConstructionWorks" || cause == "roadMaintenance" -> LiveKind.Works
            else -> LiveKind.Hazard
        }
        return LiveEvent(
            id, kind, points.toList(), instant(from), instant(until), delay, closed, road, text, source, instant(updated),
        )
    }
}

private class DatexHandler(private val source: String) : DefaultHandler2() {
    val events = mutableListOf<LiveEvent>()
    var datex = false
    private var record: Record? = null
    private val value = StringBuilder()
    private var latitude: Double? = null
    private var comment = false
    private var atStart = false

    // Ohne DTD gibt es keine Entitäten, weder fremde noch sich selbst aufblähende.
    override fun startDTD(name: String?, publicId: String?, systemId: String?): Unit = throw SAXException("DTD")
    override fun resolveEntity(publicId: String?, systemId: String?) = InputSource("".reader())

    override fun startElement(uri: String, localName: String, qName: String, attributes: Attributes) {
        value.setLength(0)
        when (localName) {
            "publicationTime" -> datex = true
            "situationRecord" -> {
                val type = attributes.getValue("http://www.w3.org/2001/XMLSchema-instance", "type").orEmpty()
                record = Record(attributes.getValue("id").orEmpty(), type.substringAfter(':'))
            }
            "generalPublicComment" -> comment = true
            // In TPEG-Strecken steht „to“ vor „from“.
            "from" -> atStart = true
        }
    }

    override fun characters(ch: CharArray, start: Int, length: Int) {
        if (value.length < 100_000) value.appendRange(ch, start, start + length)
    }

    override fun endElement(uri: String, localName: String, qName: String) {
        val record = record ?: return
        val text = value.toString().trim()
        value.setLength(0)
        when (localName) {
            "latitude" -> latitude = text.toDoubleOrNull()
            "longitude" -> point(latitude, text.toDoubleOrNull())?.let {
                record.points.add(if (atStart) 0 else record.points.size, it)
            }
            "posList" -> text.split(Regex("\\s+")).chunked(2).forEach { pair ->
                point(pair[0].toDoubleOrNull(), pair.getOrNull(1)?.toDoubleOrNull())?.let(record.points::add)
            }
            "from" -> atStart = false
            "situationRecordVersionTime" -> record.updated = text
            "overallStartTime" -> record.from = text
            "overallEndTime" -> record.until = text
            "validityStatus" -> record.suspended = text == "suspended"
            "roadName", "roadNumber" -> if (text.isNotEmpty()) record.road = text
            "value" -> if (comment && record.text == null && text.isNotEmpty()) record.text = text.take(300)
            "generalPublicComment" -> comment = false
            "causeType" -> record.cause = text
            "roadOrCarriagewayOrLaneManagementType" -> record.management = text
            "delayTimeValue" -> record.delay = text.toDoubleOrNull()?.roundToInt()?.takeIf { it > 0 }
            "situationRecord" -> {
                if (events.size < 20_000) record.event(source)?.let(events::add)
                this.record = null
            }
        }
    }
}
