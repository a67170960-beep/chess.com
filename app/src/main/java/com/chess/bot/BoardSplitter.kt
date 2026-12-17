package com.chess.bot

import android.graphics.Bitmap

class BoardSplitter {
    data class Board(val x: Int, val y: Int, val size: Int)

    fun findBoard(bmp: Bitmap): Board {
        val size = minOf(bmp.width, bmp.height) * 75 / 100
        val x = (bmp.width - size) / 2
        val y = (bmp.height - size) / 2
        return Board(x, y, size)
    }

    fun cutCells(bmp: Bitmap, board: Board): List<Bitmap> {
        val cell = board.size / 8
        val out = ArrayList<Bitmap>(64)
        for (r in 0..7) for (c in 0..7) {
            out.add(Bitmap.createBitmap(bmp, board.x + c * cell, board.y + r * cell, cell, cell))
        }
        return out
    }

    fun cellCenters(board: Board): List<Pair<Int, Int>> {
        val cell = board.size / 8
        val out = ArrayList<Pair<Int, Int>>(64)
        for (r in 0..7) for (c in 0..7)
            out.add(Pair(board.x + c * cell + cell / 2, board.y + r * cell + cell / 2))
        return out
    }
}
