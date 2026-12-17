package com.void.chessbot

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.view.MotionEvent
import android.view.View

class BoardOverlayView(context: Context) : View(context) {
    private val points = mutableListOf<Pair<Float, Float>>()
    private val paint = Paint().apply {
        color = Color.RED
        strokeWidth = 6f
        style = Paint.Style.STROKE
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        points.forEachIndexed { i, (x, y) ->
            canvas.drawCircle(x, y, 24f, paint)
            canvas.drawText("${'A' + (i % 8)}${8 - i / 8}", x + 28f, y + 8f, Paint().apply {
                color = Color.WHITE
                textSize = 36f
            })
        }
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (event.action == MotionEvent.ACTION_UP) {
            points.add(event.x to event.y)
            if (points.size > 64) points.removeAt(0)
            invalidate()
        }
        return true
    }

    fun getPoints(): List<Pair<Float, Float>> = points
}
