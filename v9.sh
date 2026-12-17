#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/chess-bot-android

# ScreenCaptureService.kt — исправлен smart cast
cat << 'KT' > app/src/main/java/com/chess/bot/ScreenCaptureService.kt
package com.chess.bot

import android.app.Service
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.IBinder
import java.nio.ByteBuffer

class ScreenCaptureService : Service() {
    private var mediaProjection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val resultCode = intent?.getIntExtra("resultCode", 0) ?: 0
        val data = intent?.getParcelableExtra<Intent>("data")
        if (data == null) return START_NOT_STICKY
        val mpm = getSystemService(MediaProjectionManager::class.java)
        mediaProjection = mpm.getMediaProjection(resultCode, data)
        val metrics = resources.displayMetrics
        imageReader = ImageReader.newInstance(metrics.widthPixels, metrics.heightPixels, PixelFormat.RGBA_8888, 2)
        virtualDisplay = mediaProjection?.createVirtualDisplay(
            "screen", metrics.widthPixels, metrics.heightPixels, metrics.densityDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            imageReader?.surface, null, null
        )
        instance = this
        return START_STICKY
    }

    fun capture(): Bitmap? {
        val image = imageReader?.acquireLatestImage() ?: return null
        val plane = image.planes[0]
        val buffer: ByteBuffer = plane.buffer
        val pixelStride = plane.pixelStride
        val rowStride = plane.rowStride
        val rowPadding = rowStride - pixelStride * image.width
        val bmp = Bitmap.createBitmap(image.width + rowPadding / pixelStride, image.height, Bitmap.Config.ARGB_8888)
        bmp.copyPixelsFromBuffer(buffer)
        image.close()
        return Bitmap.createBitmap(bmp, 0, 0, image.width, image.height)
    }

    companion object {
        var instance: ScreenCaptureService? = null
    }
}
KT

# MainActivity.kt — с корректным запуском сервиса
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
KT

# BotLoop.kt
cat << 'KT' > app/src/main/java/com/chess/bot/BotLoop.kt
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
                    val fromIdx = move[0] - 'a' + (8 - move[1].digitToInt()) * 8
                    val toIdx = move[2] - 'a' + (8 - move[3].digitToInt()) * 8
                    val centers = splitter.cellCenters(board)
                    val (fx, fy) = centers[fromIdx]
                    val (tx, ty) = centers[toIdx]
                    tap(fx.toFloat(), fy.toFloat())
                    Thread.sleep(250)
                    tap(tx.toFloat(), ty.toFloat())
                    Thread.sleep(2000)
                } catch (e: Exception) {
                    Thread.sleep(1000)
                }
            }
        }.start()
    }

    fun stop() { running = false }
}
KT

# BoardSplitter с cellCenters
cat << 'KT' > app/src/main/java/com/chess/bot/BoardSplitter.kt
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
KT

echo "[+] v9 применён"
