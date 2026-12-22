package com.immaginet.talky.ui

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Test
import org.w3c.dom.Element

class TestiTest {
    private val res = File("src/main/res")
    private val languages = "ar de es fr in it ja ko ms pl pt-rBR ru th tr vi zh-rCN zh-rTW".split(" ")

    /** Le chiavi traducibili di un file, con i loro segnaposto. */
    private fun strings(folder: String, file: String): Map<String, List<String>> {
        val document = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File(res, "$folder/$file"))
        val nodes = document.getElementsByTagName("string")
        return (0 until nodes.length).map { nodes.item(it) as Element }
            .filter { it.getAttribute("translatable") != "false" }
            .associate { element ->
                val text = element.textContent
                check(text.none { it.code == 0x2014 || it.code == 0x2013 }) { "$folder/$file: trattino lungo in $text" }
                element.getAttribute("name") to Regex("%(\\d\\$)?[sd]").findAll(text).map { it.value }.sorted().toList()
            }
    }

    @Test
    fun `ogni lingua ha gli stessi testi e gli stessi segnaposto`() {
        for (file in listOf("strings.xml", "strings_ui.xml")) {
            val base = strings("values", file)
            languages.forEach { assertEquals("$it $file", base, strings("values-$it", file)) }
        }
    }
}
