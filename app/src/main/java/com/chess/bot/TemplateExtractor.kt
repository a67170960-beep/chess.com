package com.chess.bot

import android.graphics.Bitmap

class TemplateExtractor {
    // начальная позиция: 8x8, где какие фигуры
    private val startLayout = arrayOf(
        "br","bn","bb","bq","bk","bb","bn","br",
        "bp","bp","bp","bp","bp","bp","bp","bp",
        "","","","","","","","",
        "","","","","","","","",
        "","","","","","","","",
        "","","","","","","","",
        "wp","wp","wp","wp","wp","wp","wp","wp",
        "wr","wn","wb","wq","wk","wb","wn","wr"
    )

    fun extract(cells: List<Bitmap>): Map<String, Bitmap> {
        val out = HashMap<String, Bitmap>()
        cells.forEachIndexed { i, bmp ->
            val name = startLayout[i]
            if (name.isNotEmpty() && !out.containsKey(name)) {
                out[name] = bmp
            }
        }
        return out
    }
}
