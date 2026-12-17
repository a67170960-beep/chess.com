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
    private var botLoop: BotLoop? = null
    private var projectionResultCode: Int = 0
    private var projectionData: Intent? = null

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
            val m = matcher
            if (m == null) { tvStatus.text = "Сначала калибровка"; return@setOnClickListener }
            val data = projectionData
            if (data == null) { tvStatus.text = "Нет разрешения на экран"; return@setOnClickListener }
            val svc = Intent(this, ScreenCaptureService::class.java).apply {
                putExtra("resultCode", projectionResultCode)
                putExtra("data", data)
            }
            startService(svc)
            stockfish = StockfishEngine(this)
            stockfish.start()
            botLoop = BotLoop(
                splitter, m, stockfish,
                capture = { ScreenCaptureService.instance?.capture() },
                tap = { x, y -> ChessAccessibilityService.instance?.tap(x, y) }
            )
            botLoop?.start()
            tvStatus.text = "Старт"
        }

        btnStop.setOnClickListener {
            botLoop?.stop()
            stockfish.stop()
            tvStatus.text = "Остановлено"
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 1001) {
            projectionResultCode = resultCode
            projectionData = data
        }
    }
}
