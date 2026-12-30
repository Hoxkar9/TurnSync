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
    @Test fun monthly() {
        val ctx = InstrumentationRegistry.getInstrumentation().context
        val bytes = ctx.assets.open("monthly.pdf").use { it.readBytes() }
        val rows = requireNotNull(Monthly.read(InstrumentationRegistry.getInstrumentation().targetContext,bytes,true))
        check(rows.size == 5)
        check(rows.last().take(4) == listOf("4","2","12","2026"))
        for (row in rows) {
            check(row.size == 35 && row[4]=="m T4" && row[5]=="" && row[6]=="m10" && row.last()=="LC")
            check(row.none { it.contains("Ficticio") })
        }
        check(Monthly.read(InstrumentationRegistry.getInstrumentation().targetContext,bytes,false)==rows)
        val plain = ctx.assets.open("demo.pdf").use { it.readBytes() }
        check(runCatching { Monthly.read(InstrumentationRegistry.getInstrumentation().targetContext,plain,true) }.isFailure)
        check(Monthly.read(InstrumentationRegistry.getInstrumentation().targetContext,plain,false)==null)
    }
    @Test fun annual() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val bytes = instrumentation.context.assets.open("annual.pdf").use { it.readBytes() }
        val metadata = mutableListOf<Map<String,Any>>()
        val rows = requireNotNull(Monthly.read(instrumentation.targetContext, bytes,true,metadata))
        check(rows.size==24 && rows[1].size==33)
        check(rows.filter { it[1]=="1" }.sumOf { it.size-4 }==366)
        check(rows[0][6]=="LC" && rows.last()[12]=="Vt")
        check(metadata.first()["category"]=="C" && metadata.first()["site"]=="T123")
        check(metadata.first()["yellow"]==true && metadata.last()["yellow"]==false)
        check(metadata.first()["rule"]=="m8:08:00-15:00")
    }
    @Test fun february() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val bytes = instrumentation.context.assets.open("february.pdf").use { it.readBytes() }
        val metadata = mutableListOf<Map<String,Any>>()
        val row = requireNotNull(Monthly.read(instrumentation.targetContext,bytes,true,metadata)).single()
        check(row.size==33 && row[2]=="2" && row[3]=="2028" && row[4]=="t T4")
        check(metadata.single()["site"]=="T123" && metadata.single()["category"]=="C")
    }
}
