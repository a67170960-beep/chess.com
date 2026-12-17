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
    private lateinit var matcher: TemplateMatcher
    private lateinit var splitter: BoardSplitter
    private lateinit var extractor: TemplateExtractor

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        val tvStatus = findViewById<TextView>(R.id.tvStatus)
        val tvMove = findViewById<TextView>(R.id.tvMove)
        val btnCalibrate = findViewById<Button>(R.id.btnCalibrate)
        val btnStart = findViewById<Button>(R.id.btnStart)
        val btnStop = findViewById<Button>(R.id.btnStop)

        splitter = BoardSplitter()
        extractor = TemplateExtractor()

        val mpm = getSystemService(MediaProjectionManager::class.java)
        startActivityForResult(mpm.createScreenCaptureIntent(), 1001)

        btnCalibrate.setOnClickListener {
            tvStatus.text = "Загрузка шаблонов..."
            loadTemplatesFromFile(tvStatus)
        }

        btnStart.setOnClickListener {
            tvStatus.text = "Старт"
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

    private fun loadTemplatesFromFile(tvStatus: TextView) {
        // берём board.png из Download
        val f = File("/sdcard/Download/board.png")
        if (!f.exists()) {
            tvStatus.text = "board.png не найден в Download"
            return
        }
        val bmp = BitmapFactory.decodeFile(f.absolutePath)
        val board = splitter.findBoard(bmp) ?: run {
            tvStatus.text = "Доска не найдена"
            return
        }
        val cells = splitter.cutCells(bmp, board)
        val tpls = extractor.extract(cells)
        matcher = TemplateMatcher(tpls)
        tvStatus.text = "Шаблоны загружены: ${tpls.size} фигур"
    }
}
