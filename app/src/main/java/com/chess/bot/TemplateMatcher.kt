package com.chess.bot

import android.graphics.Bitmap
import android.graphics.Color
import kotlin.math.abs

class TemplateMatcher(private val templates: Map<String, Bitmap>) {

    fun match(cell: Bitmap): String {
        var best = ""
        var bestScore = Double.MAX_VALUE
        for ((name, tpl) in templates) {
            val s = diff(cell, tpl)
            if (s < bestScore) { bestScore = s; best = name }
        }
        // если слишком большое отличие — пустая клетка
        return if (bestScore > 55.0) "" else best
    }

    private fun diff(a: Bitmap, b: Bitmap): Double {
        val sa = Bitmap.createScaledBitmap(a, 32, 32, true)
        val sb = Bitmap.createScaledBitmap(b, 32, 32, true)
        var sum = 0.0
        for (y in 0 until 32) for (x in 0 until 32) {
            val ca = sa.getPixel(x, y)
            val cb = sb.getPixel(x, y)
            sum += abs(Color.red(ca) - Color.red(cb)) +
                   abs(Color.green(ca) - Color.green(cb)) +
                   abs(Color.blue(ca) - Color.blue(cb))
        }
        return sum / (32 * 32 * 3)
    }

    fun toFen(cells: List<Bitmap>): String {
        val sb = StringBuilder()
        for (r in 0..7) {
            var empty = 0
            for (c in 0..7) {
                val p = match(cells[r * 8 + c])
                if (p.isEmpty()) empty++
                else {
                    if (empty > 0) { sb.append(empty); empty = 0 }
                    sb.append(fenChar(p))
                }
            }
            if (empty > 0) sb.append(empty)
            if (r < 7) sb.append('/')
        }
        return "$sb w - - 0 1"
    }

    private fun fenChar(p: String): Char = when (p) {
        "wp" -> 'P'; "wn" -> 'N'; "wb" -> 'B'; "wr" -> 'R'; "wq" -> 'Q'; "wk" -> 'K'
        "bp" -> 'p'; "bn" -> 'n'; "bb" -> 'b'; "br" -> 'r'; "bq" -> 'q'; "bk" -> 'k'
        else -> '?'
    }
}
