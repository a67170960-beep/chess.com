package com.chess.bot

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.projection.MediaProjectionManager
import android.os.Bundle
import android.widget.Button
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity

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
                val bmp: Bitmap = assets.open("board.png").use { BitmapFactory.decodeStream(it) }
                val board = splitter.findBoard(bmp)
                val cells = splitter.cutCells(bmp, board)
                val tpls = extractor.extract(cells)
                matcher = TemplateMatcher(tpls)
                tvStatus.text = "Шаблонов: ${tpls.size}, доска: ${board.size}"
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
