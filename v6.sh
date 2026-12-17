#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/chess-bot-android

cat << 'KT' > app/src/main/java/com/chess/bot/MainActivity.kt
package com.chess.bot

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.projection.MediaProjectionManager
import android.os.Bundle
import android.widget.Button
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import java.io.File

class MainActivity : AppCompatActivity() {
    private lateinit var stockfish: StockfishEngine
    private var matcher: TemplateMatcher? = null
    private var splitter = BoardSplitter()
    private var extractor = TemplateExtractor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        val tvStatus = findViewById<TextView>(R.id.tvStatus)
        val tvMove = findViewById<TextView>(R.id.tvMove)
        val btnCalibrate = findViewById<Button>(R.id.btnCalibrate)
        val btnStart = findViewById<Button>(R.id.btnStart)
        val btnStop = findViewById<Button>(R.id.btnStop)

        val mpm = getSystemService(MediaProjectionManager::class.java)
        startActivityForResult(mpm.createScreenCaptureIntent(), 1001)

        btnCalibrate.setOnClickListener {
            try {
                val dir = filesDir
                val f = File(dir, "board.png")
                tvStatus.text = "Путь: ${f.absolutePath}\nСуществует: ${f.exists()}"
                if (!f.exists()) {
                    tvStatus.text += "\nФайл не найден. Положи board.png в filesDir"
                    return@setOnClickListener
                }
                val bmp: Bitmap = BitmapFactory.decodeFile(f.absolutePath)
                if (bmp == null) {
                    tvStatus.text += "\nНе удалось декодировать"
                    return@setOnClickListener
                }
                val board = splitter.findBoard(bmp)
                val cells = splitter.cutCells(bmp, board)
                val tpls = extractor.extract(cells)
                matcher = TemplateMatcher(tpls)
                tvStatus.text += "\nШаблонов: ${tpls.size}, размер доски: ${board.size}"
            } catch (e: Exception) {
                tvStatus.text = "Ошибка: ${e.message}"
            }
        }

        btnStart.setOnClickListener {
            tvStatus.text = "Старт"
            val m = matcher
            if (m == null) { tvStatus.text = "Сначала калибровка"; return@setOnClickListener }
            Thread {
                try {
                    stockfish = StockfishEngine(this)
                    stockfish.start()
                    val move = stockfish.getBestMove("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
                    runOnUiThread { tvMove.text = "Ход: $move"; tvStatus.text = "Готово" }
                } catch (e: Exception) {
                    runOnUiThread { tvStatus.text = "Ошибка: ${e.message}" }
                }
            }.start()
        }

        btnStop.setOnClickListener {
            stockfish.stop()
            tvStatus.text = "Остановлено"
        }
    }
}
KT

cat << 'KT' > app/src/main/java/com/chess/bot/BoardSplitter.kt
package com.chess.bot

import android.graphics.Bitmap

class BoardSplitter {
    data class Board(val x: Int, val y: Int, val size: Int)

    fun findBoard(bmp: Bitmap): Board {
        // ищем доску по квадрату в центре (для 1080x2400 это ~780px)
        val size = minOf(bmp.width, bmp.height) * 75 / 100
        val x = (bmp.width - size) / 2
        val y = (bmp.height - size) / 2
        return Board(x, y, size)
    }

    fun cutCells(bmp: Bitmap, board: Board): List<Bitmap> {
        val cell = board.size / 8
        val out = ArrayList<Bitmap>(64)
        for (r in 0..7) for (c in 0..7) {
            val x = board.x + c * cell
            val y = board.y + r * cell
            out.add(Bitmap.createBitmap(bmp, x, y, cell, cell))
        }
        return out
    }
}
KT

echo "[+] v6 применён"
