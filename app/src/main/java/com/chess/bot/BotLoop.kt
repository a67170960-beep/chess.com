package com.chess.bot

import android.graphics.Bitmap

class BotLoop(
    private val splitter: BoardSplitter,
    private val matcher: TemplateMatcher,
    private val stockfish: StockfishEngine,
    private val capture: () -> Bitmap?,
    private val tap: (Float, Float) -> Unit
) {
    @Volatile private var running = false

    fun start() {
        running = true
        Thread {
            while (running) {
                try {
                    val screen = capture() ?: continue
                    val board = splitter.findBoard(screen)
                    val cells = splitter.cutCells(screen, board)
                    val fen = matcher.toFen(cells)
                    val move = stockfish.getBestMove(fen, 1000) ?: continue
                    val (from, to) = parseMove(move)
                    val centers = splitter.cellCenters(board)
                    val fromIdx = from
                    val toIdx = to
                    val (fx, fy) = centers[fromIdx]
                    val (tx, ty) = centers[toIdx]
                    tap(fx.toFloat(), fy.toFloat())
                    Thread.sleep(300)
                    tap(tx.toFloat(), ty.toFloat())
                    Thread.sleep(2000)
                } catch (e: Exception) {
                    Thread.sleep(1000)
                }
            }
        }.start()
    }

    fun stop() { running = false }

    private fun parseMove(move: String): Pair<Int, Int> {
        // e2e4 -> from index (row,col) to index
        val f = move[0] - 'a' + (8 - move[1].digitToInt()) * 8
        val t = move[2] - 'a' + (8 - move[3].digitToInt()) * 8
        return Pair(f, t)
    }
}
