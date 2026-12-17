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
    private lateinit var captureService: ScreenCaptureService
    private lateinit var botLoop: BotLoop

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
            val f = File("/storage/emulated/0/Download/board.png")
            if (!f.exists()) { tvStatus.text = "board.png не найден"; return@setOnClickListener }
            val bmp = BitmapFactory.decodeFile(f.absolutePath)
            val board = splitter.findBoard(bmp)
            val cells = splitter.cutCells(bmp, board)
            val tpls = extractor.extract(cells)
            matcher = TemplateMatcher(tpls)
            tvStatus.text = "Шаблоны загружены: ${tpls.size} фигур"
        }

        btnStart.setOnClickListener {
            tvStatus.text = "Старт"
            stockfish = StockfishEngine(this)
            stockfish.start()
            botLoop = BotLoop(
                splitter, matcher, stockfish,
                capture = { captureService.capture() },
                tap = { x, y -> ChessAccessibilityService.instance?.tap(x, y) }
            )
            botLoop.start()
        }

        btnStop.setOnClickListener {
            botLoop.stop()
            stockfish.stop()
            tvStatus.text = "Остановлено"
        }
    }
}
