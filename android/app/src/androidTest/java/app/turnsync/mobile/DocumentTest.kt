package app.turnsync.mobile

import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Test
import java.io.File

class DocumentTest {
    private fun checkFile(name: String) {
        val ctx = InstrumentationRegistry.getInstrumentation().context
        val file = File.createTempFile("demo", ".tmp", InstrumentationRegistry.getInstrumentation().targetContext.cacheDir)
        try {
            ctx.assets.open(name).use { input -> file.outputStream().use { input.copyTo(it) } }
            val rows = Documents.read(file, name.substringAfterLast('.'))
            check(rows.drop(1) == listOf(
                listOf("Z101","2026-07-14","N","22:00","06:00"),
                listOf("Z102","2026-07-15","M","06:00","14:00")
            )) { rows.toString() }
        } finally { file.delete() }
    }
    @Test fun csv() = checkFile("demo.csv")
    @Test fun xls() = checkFile("demo.xls")
    @Test fun xlsx() = checkFile("demo.xlsx")
    @Test fun jpg() = checkFile("demo.jpg")
    @Test fun png() = checkFile("demo.png")
    @Test fun pdf() = checkFile("demo.pdf")
    @Test fun scanned() = checkFile("scan.pdf")
}
