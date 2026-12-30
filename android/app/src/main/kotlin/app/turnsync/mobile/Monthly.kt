package app.turnsync.mobile

import android.content.Context
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import com.tom_roush.pdfbox.text.TextPosition
import java.util.GregorianCalendar
import java.util.Calendar
import android.graphics.Color
import com.tom_roush.pdfbox.rendering.PDFRenderer
import kotlin.math.roundToInt

// Only export known roster tokens. Never pass the PDF text or personnel columns to Flutter.
object Monthly {
    private val months = "ENERO FEBRERO MARZO ABRIL MAYO JUNIO JULIO AGOSTO SEPTIEMBRE OCTUBRE NOVIEMBRE DICIEMBRE".split(" ")
    private val known = "m t N MG MG1 m8 m10 tp TG TG1 tr NG L F LC LV".split(" ")
    private data class Glyph(val x: Float, val y: Float, val value: String)
    private fun join(items: List<Glyph>) = items.sortedBy { it.x }.joinToString("") { it.value }

    private fun safeCode(token: String) =
        if (token in known || token in known.map { "V$it" } ||
            token in listOf("VM","VT","V","")) token else "?"

    // Each two-month section has its own day centres. Month lengths include leap years.
    private fun annualRows(lines: List<List<Glyph>>, page: Int, title: String,
                           output: MutableList<List<String>>, meta: (Float) -> Unit) {
        val year = Regex("20[0-9]{2}").find(title)!!.value.toInt()
        val pair = months.indices.filter { title.contains(months[it]) }
        require(pair.size == 2 && pair.last() == pair.first()+1)
        val lengths = pair.map { GregorianCalendar(year,it,1).getActualMaximum(Calendar.DAY_OF_MONTH) }
        val labels = lengths.flatMap { count -> (1..count).map { it.toString() } }
        val expected = labels.joinToString("")
        val header = lines.first { join(it).endsWith(expected) }
        val digits = header.sortedBy { it.x }.takeLast(expected.length)
        var offset = 0
        val centres = labels.map { label ->
            val start = offset
            offset += label.length
            (digits[start].x + digits[offset-1].x)/2
        }
        val radius = (centres.last()-centres.first())/(centres.size-1)/2
        require(radius > 0)
        var row = 0
        for (line in lines) {
            val y = line.first().y
            if (y < header.first().y + 13) continue
            val cells = centres.map { x -> safeCode(join(line.filter { it.x >= x-radius && it.x < x+radius })) }
            if (cells.count { it.isNotEmpty() && it!="?" } < cells.size/2) continue
            row++
            for (i in 0..1) {
                val start = if (i==0) 0 else lengths.first()
                output.add(listOf("$page","$row","${pair[i]+1}","$year") +
                    cells.subList(start,start+lengths[i]))
                meta(y)
            }
        }
        require(row>0)
    }

    fun read(context: Context, bytes: ByteArray, strict: Boolean,
             metadata: MutableList<Map<String,Any>> = mutableListOf()): List<List<String>>? {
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
                        if (text.unicode.isNotBlank()) {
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
                val annualTitle = lines.map { join(it).uppercase() }.firstOrNull { title ->
                    months.count { title.contains(it) } == 2 && title.contains("20")
                }
                val markers = lines.filter { join(it.filter { g -> g.x < width*0.296f }).contains("PROG") }
                if (annualTitle == null && markers.isEmpty() && !strict && output.isEmpty() && page==1) return null
                require(width in 400f..1600f && doc.getPage(page-1).cropBox.height in 200f..1600f)
                val image = PDFRenderer(doc).renderImage(page-1)
                fun meta(y: Float) {
                    val headerY = lines.last { it.first().y < y && join(it).contains("1234567891011121314") }.first().y
                    val left = lines.filter { it.first().y in (headerY-55)..headerY }.map { line ->
                        join(line.filter { it.x < width*0.32f }).uppercase()
                    }
                    val category = left.lastOrNull { it.contains("COORDINADORES") || it.contains("CONDUCTORES") }
                    val site = left.lastOrNull { it.contains("T123") || it.contains("T4") }
                    val band = (width*0.08f).toInt()..(width*0.15f).toInt()
                    val yellow = band.count { x ->
                        val color = image.getPixel(x,(y-2).toInt().coerceIn(0,image.height-1))
                        Color.red(color)>220 && Color.green(color)>215 && Color.blue(color)<235
                    } > band.count()/3
                    val note = lines.filter { it.first().y in (y-7)..(y+22) }.joinToString(" ") { line -> join(line.filter { it.x < width*0.24f }) }
                    val hours = Regex("(m10|m8|MG1|MG|TG1|TG|NG|tp|tr|m|t|N):([0-2][0-9]:[0-5][0-9])-([0-2][0-9]:[0-5][0-9])").find(note)
                    val rule = if (hours != null && hours.groupValues[1] in known) hours.value else ""
                    metadata.add(mapOf(
                        "annual" to (annualTitle!=null), "yellow" to yellow, "rule" to rule,
                        "category" to when {
                            category == null -> ""
                            category.contains("COORDINADORES") -> "C"
                            else -> "D"
                        },
                        "site" to when {
                            site == null -> ""
                            site.contains("T123") -> "T123"
                            else -> "T4/T4S"
                        }))
                }
                if (annualTitle != null) {
                    annualRows(lines,page,annualTitle,output,::meta)
                    image.recycle()
                    continue
                }
                require(markers.isNotEmpty())
                var row = 0
                for (line in markers) {
                    val y = line.first().y
                    val header = lines.last { it.first().y < y && join(it).contains("1234567891011121314") }
                    val dateLine = lines.last { it.first().y < header.first().y &&
                        months.any { month -> join(it).uppercase().contains(month) } }
                    val title = join(dateLine.filter { it.x > width*0.3f }).uppercase()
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
                        val code = safeCode(token)
                        val site = join(cell.filter { it.y >= (y+lower)/2+1 })
                        result.add(code + when(site) {
                            "" -> ""
                            "T4","T123","T4S" -> " $site"
                            else -> " ?"
                        })
                    }
                    output.add(result)
                    meta(y)
                }
                image.recycle()
            }
        }
        require(output.isNotEmpty())
        return output
    }
}
