package com.chess.bot

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.view.View

class BoardOverlayView(context: Context) : View(context) {
    private val paint = Paint().apply {
        color = Color.RED
        strokeWidth = 6f
        style = Paint.Style.STROKE
    }
    var cells: List<Pair<Int, Int>> = emptyList()
        set(value) { field = value; invalidate() }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        cells.forEach { (x, y) -> canvas.drawCircle(x.toFloat(), y.toFloat(), 18f, paint) }
    }
}
