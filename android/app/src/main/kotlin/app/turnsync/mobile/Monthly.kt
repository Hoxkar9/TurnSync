package app.turnsync.mobile

import android.content.Context
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import com.tom_roush.pdfbox.text.TextPosition
import java.util.GregorianCalendar
import java.util.Calendar
import kotlin.math.abs
import kotlin.math.roundToInt

// Only export known roster tokens. Never pass the PDF text or personnel columns to Flutter.
object Monthly {
    private val months = "ENERO FEBRERO MARZO ABRIL MAYO JUNIO JULIO AGOSTO SEPTIEMBRE OCTUBRE NOVIEMBRE DICIEMBRE".split(" ")
    private val known = "m t N MG MG1 m8 m10 tp TG TG1 tr NG L F LC LV".split(" ")
    private data class Glyph(val x: Float, val y: Float, val value: String)
    private fun join(items: List<Glyph>) = items.sortedBy { it.x }.joinToString("") { it.value }

    fun read(context: Context, bytes: ByteArray, strict: Boolean): List<List<String>>? {
        PDFBoxResourceLoader.init(context.applicationContext)
        val output = mutableListOf<List<String>>()
        PDDocument.load(bytes).use { doc ->
            require(doc.numberOfPages in 1..36)
            for (page in 1..doc.numberOfPages) {
                val width = doc.getPage(page-1).cropBox.width
                val glyphs = mutableListOf<Glyph>()
                val reader = object : PDFTextStripper() {
                    override fun processTextPosition(text: TextPosition) {
                        val x = text.xDirAdj + text.widthDirAdj / 2
                        if (x > width * 0.26f && text.unicode.isNotBlank()) {
                            require(glyphs.size < 50000)
                            glyphs.add(Glyph(x, text.yDirAdj, text.unicode))
                        }
                    }
                }
                reader.startPage = page
                reader.endPage = page
                reader.getText(doc)
                val lines = mutableListOf<MutableList<Glyph>>()
                for (g in glyphs.sortedBy { it.y }) {
                    if (lines.isEmpty() || g.y-lines.last().first().y > 1.5f) lines.add(mutableListOf())
                    lines.last().add(g)
                }
                val markers = lines.filter { join(it.filter { g -> g.x < width*0.296f }).contains("PROG") }
                if (markers.isEmpty() && !strict && output.isEmpty() && page==1) return null
                require(markers.isNotEmpty())
                var row = 0
                for (line in markers) {
                    val y = line.first().y
                    val header = lines.last { it.first().y < y && join(it).contains("1234567891011121314") }
                    val dateLine = lines.last { it.first().y < header.first().y &&
                        months.any { month -> join(it).uppercase().contains(month) } }
                    val title = join(dateLine).uppercase()
                    val month = months.indexOfFirst { title.contains(it) } + 1
                    val year = Regex("20[0-9]{2}").find(title)!!.value.toInt()
                    val days = GregorianCalendar(year, month-1, 1).getActualMaximum(Calendar.DAY_OF_MONTH)
                    val digits = header.filter { it.x > width*0.29f }.sortedBy { it.x }
                    require(join(digits)==(1..days).joinToString(""))
                    val first = digits.first().x
                    val step = ((digits.last().x+digits[digits.size-2].x)/2-first)/(days-1)
                    require(step > 0)
                    val lower = lines.first { it.first().y-y in 10f..22f &&
                        join(it.filter { g -> g.x < width*0.296f }).contains("REAL") }.first().y
                    val cells = glyphs.filter { it.y >= y-7 && it.y < lower+8 }
                        .groupBy { ((it.x-first)/step).roundToInt() }
                    val result = mutableListOf("$page", "${++row}", "$month", "$year")
                    for (i in 0 until days) {
                        val cell = cells[i].orEmpty()
                        val top = cell.filter { it.y < (y+lower)/2+1 }
                            .sortedWith(compareBy<Glyph> { (it.y-y+7).toInt()/8 }.thenBy { it.x })
                        val token = top.joinToString("") { it.value }
                        val code = if (token in known || token in known.map { "V$it" } ||
                            token in listOf("VM","VT","V","")) token else "?"
                        val site = join(cell.filter { it.y >= (y+lower)/2+1 })
                        result.add(code + when(site) {
                            "" -> ""
                            "T4","T123","T4S" -> " $site"
                            else -> " ?"
                        })
                    }
                    output.add(result)
                }
            }
        }
        require(output.isNotEmpty())
        return output
    }
}
