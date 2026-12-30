package app.turnsync.mobile

import android.graphics.*
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.util.Xml
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import jxl.Workbook
import org.apache.commons.csv.CSVFormat
import org.xmlpull.v1.XmlPullParser
import java.io.File
import java.util.zip.ZipFile
import kotlin.math.abs

object Documents {
    fun read(file: File, extension: String): List<List<String>> {
        require(file.length() in 1..12_000_000L)
        val rows = when (extension.lowercase()) {
            "csv" -> {
                val text = file.readText().removePrefix("\uFEFF")
                val first = text.lineSequence().first()
                val sep = listOf(';', ',', '\t').maxBy { c -> first.count { it == c } }
                CSVFormat.DEFAULT.builder().setDelimiter(sep).build()
                    .parse(text.reader()).use { parser -> parser.take(5002).map { it.toList() } }
            }
            "xls" -> {
                val book = Workbook.getWorkbook(file)
                try {
                    val sheet = book.getSheet(0)
                    require(sheet.rows <= 5001 && sheet.columns <= 64)
                    List(sheet.rows) { i -> sheet.getRow(i).map { it.contents } }
                } finally { book.close() }
            }
            "xlsx" -> excel(file)
            "jpg", "jpeg", "png" -> {
                val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(file.path, opts)
                require(opts.outWidth.toLong() * opts.outHeight in 1..50000000L)
                opts.inJustDecodeBounds = false
                while (maxOf(opts.outWidth, opts.outHeight) / opts.inSampleSize.coerceAtLeast(1) > 3200)
                    opts.inSampleSize = opts.inSampleSize.coerceAtLeast(1) * 2
                val image = requireNotNull(BitmapFactory.decodeFile(file.path, opts))
                // Match the resolution used for PDF pages, including small screenshots.
                val scale = minOf(2.0, 2400.0 / maxOf(image.width, image.height))
                val scaled = Bitmap.createScaledBitmap(image, (image.width*scale).toInt(),
                    (image.height*scale).toInt(), true)
                if (scaled !== image) image.recycle()
                recognize(scaled)
            }
            "pdf" -> PdfRenderer(ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)).use { pdf ->
                require(pdf.pageCount in 1..36)
                (0 until pdf.pageCount).flatMap { index ->
                    pdf.openPage(index).use { page ->
                        val scale = 2400.0 / maxOf(page.width, page.height)
                        val image = Bitmap.createBitmap((page.width*scale).toInt(),
                            (page.height*scale).toInt(), Bitmap.Config.ARGB_8888)
                        image.eraseColor(Color.WHITE)
                        page.render(image, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        recognize(image)
                    }
                }
            }
            else -> error("Unsupported format")
        }
        require(rows.size in 1..5001 && rows.all { it.size <= 64 })
        return rows.filter { row -> row.any { it.isNotBlank() } }
    }

    private fun recognize(bitmap: Bitmap): List<List<String>> {
        val client = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        try {
            val text = Tasks.await(client.process(InputImage.fromBitmap(bitmap, 0)))
            val words = text.textBlocks.flatMap { it.lines }.flatMap { it.elements }
                .mapNotNull { e -> e.boundingBox?.let { it to e.text } }
                .sortedBy { it.first.centerY() }
            val lines = mutableListOf<MutableList<Pair<Rect, String>>>()
            for (word in words) {
                val prev = lines.lastOrNull()?.first()?.first
                if (prev == null || abs(prev.centerY()-word.first.centerY()) > prev.height()*0.6)
                    lines.add(mutableListOf())
                lines.last().add(word)
            }
            require(lines.isNotEmpty())
            return lines.map { line -> line.sortedBy { it.first.left }.map { it.second } }
        } finally { client.close(); bitmap.recycle() }
    }

    private fun excel(file: File): List<List<String>> = ZipFile(file).use { zip ->
        fun parse(path: String, visit: (XmlPullParser) -> Unit) {
            val entry = requireNotNull(zip.getEntry(path))
            require(entry.size in 1..16000000L)
            zip.getInputStream(entry).use { stream ->
                val xml = Xml.newPullParser()
                xml.setInput(stream, null)
                while (xml.next() != XmlPullParser.END_DOCUMENT) {
                    if (xml.eventType == XmlPullParser.START_TAG) visit(xml)
                }
            }
        }
        val strings = mutableListOf<String>()
        if (zip.getEntry("xl/sharedStrings.xml") != null) {
            parse("xl/sharedStrings.xml") { x ->
                if (x.name == "si") strings.add("")
                if (x.name == "t") strings[strings.lastIndex] += x.nextText()
            }
        }
        val rows = mutableListOf<MutableList<String>>()
        var type: String? = null
        parse("xl/worksheets/sheet1.xml") { x ->
            when (x.name) {
                "row" -> { require(rows.size < 5001); rows.add(mutableListOf()) }
                "c" -> {
                    val letters = x.getAttributeValue(null,"r").takeWhile { it.isLetter() }
                    val col = letters.fold(0) { n, c -> n*26 + (c-'A')+1 }
                    require(col in 1..64)
                    while (rows.last().size < col) rows.last().add("")
                    type = x.getAttributeValue(null, "t")
                }
                "v", "t" -> {
                    val v = x.nextText()
                    val row = rows.last()
                    row[row.lastIndex] += if (type == "s") strings[v.toInt()] else v
                }
            }
        }
        rows
    }
}
