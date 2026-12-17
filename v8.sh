#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/chess-bot-android

cat << 'KT' > app/src/main/java/com/chess/bot/BoardSplitter.kt
package com.chess.bot

import android.graphics.Bitmap

class BoardSplitter {
    data class Board(val x: Int, val y: Int, val size: Int)

    fun findBoard(bmp: Bitmap): Board {
        // для 1080x2400 доска примерно 780px в центре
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

    fun cellCenters(board: Board): List<Pair<Int, Int>> {
        val cell = board.size / 8
        val out = ArrayList<Pair<Int, Int>>(64)
        for (r in 0..7) for (c in 0..7)
            out.add(Pair(board.x + c * cell + cell / 2, board.y + r * cell + cell / 2))
        return out
    }
}
KT

cat << 'KT' > app/src/main/java/com/chess/bot/TemplateExtractor.kt
package com.chess.bot

import android.graphics.Bitmap

class TemplateExtractor {
    private val startLayout = arrayOf(
        "br","bn","bb","bq","bk","bb","bn","br",
        "bp","bp","bp","bp","bp","bp","bp","bp",
        "","","","","","","","",
        "","","","","","","","",
        "","","","","","","","",
        "","","","","","","","",
        "wp","wp","wp","wp","wp","wp","wp","wp",
        "wr","wn","wb","wq","wk","wb","wn","wr"
    )

    fun extract(cells: List<Bitmap>): Map<String, Bitmap> {
        val out = HashMap<String, Bitmap>()
        cells.forEachIndexed { i, bmp ->
            val name = startLayout[i]
            if (name.isNotEmpty() && !out.containsKey(name)) out[name] = bmp
        }
        return out
    }
}
KT

cat << 'KT' > app/src/main/java/com/chess/bot/TemplateMatcher.kt
package com.chess.bot

import android.graphics.Bitmap
import android.graphics.Color
import kotlin.math.abs

class TemplateMatcher(private val templates: Map<String, Bitmap>) {

    fun match(cell: Bitmap): String {
        var best = ""
        var bestScore = Double.MAX_VALUE
        for ((name, tpl) in templates) {
            val s = diff(cell, tpl)
            if (s < bestScore) { bestScore = s; best = name }
        }
        return if (bestScore > 55.0) "" else best
    }

    private fun diff(a: Bitmap, b: Bitmap): Double {
        val sa = Bitmap.createScaledBitmap(a, 32, 32, true)
        val sb = Bitmap.createScaledBitmap(b, 32, 32, true)
        var sum = 0.0
        for (y in 0 until 32) for (x in 0 until 32) {
            val ca = sa.getPixel(x, y)
            val cb = sb.getPixel(x, y)
            sum += abs(Color.red(ca) - Color.red(cb)) +
                   abs(Color.green(ca) - Color.green(cb)) +
                   abs(Color.blue(ca) - Color.blue(cb))
        }
        return sum / (32 * 32 * 3)
    }

    fun toFen(cells: List<Bitmap>): String {
        val sb = StringBuilder()
        for (r in 0..7) {
            var empty = 0
            for (c in 0..7) {
                val p = match(cells[r * 8 + c])
                if (p.isEmpty()) empty++
                else {
                    if (empty > 0) { sb.append(empty); empty = 0 }
                    sb.append(fenChar(p))
                }
            }
            if (empty > 0) sb.append(empty)
            if (r < 7) sb.append('/')
        }
        return "$sb w - - 0 1"
    }

    private fun fenChar(p: String): Char = when (p) {
        "wp" -> 'P'; "wn" -> 'N'; "wb" -> 'B'; "wr" -> 'R'; "wq" -> 'Q'; "wk" -> 'K'
        "bp" -> 'p'; "bn" -> 'n'; "bb" -> 'b'; "br" -> 'r'; "bq" -> 'q'; "bk" -> 'k'
        else -> '?'
    }
}
KT

cat << 'KT' > app/src/main/java/com/chess/bot/StockfishEngine.kt
package com.chess.bot

import android.content.Context
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter

class StockfishEngine(private val context: Context) {
    private var process: Process? = null
    private var reader: BufferedReader? = null
    private var writer: OutputStreamWriter? = null

    fun start() {
        val bin = context.filesDir.resolve("stockfish")
        if (!bin.exists()) {
            context.assets.open("stockfish").use { input ->
                bin.outputStream().use { output -> input.copyTo(output) }
            }
            bin.setExecutable(true)
        }
        process = ProcessBuilder(bin.absolutePath).start()
        reader = BufferedReader(InputStreamReader(process!!.inputStream))
        writer = OutputStreamWriter(process!!.outputStream)
        writer?.write("uci\n"); writer?.flush(); waitFor("uciok")
        writer?.write("isready\n"); writer?.flush(); waitFor("readyok")
    }

    fun getBestMove(fen: String, timeMs: Int = 1000): String? {
        writer?.write("position fen $fen\n")
        writer?.write("go movetime $timeMs\n")
        writer?.flush()
        val line = waitFor("bestmove")
        return line?.split(" ")?.getOrNull(1)
    }

    private fun waitFor(prefix: String): String? {
        var line: String?
        while (reader?.readLine().also { line = it } != null) {
            if (line!!.startsWith(prefix)) return line
        }
        return null
    }

    fun stop() {
        writer?.write("quit\n"); writer?.flush(); process?.destroy()
    }
}
KT

cat << 'KT' > app/src/main/java/com/chess/bot/ChessAccessibilityService.kt
package com.chess.bot

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.view.accessibility.AccessibilityEvent

class ChessAccessibilityService : AccessibilityService() {
    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}

    fun tap(x: Float, y: Float) {
        val path = Path()
        path.moveTo(x, y)
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, 80))
            .build()
        dispatchGesture(gesture, null, null)
    }

    companion object {
        var instance: ChessAccessibilityService? = null
    }
}
KT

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
    private var resultCode: Int = 0
    private var resultData: Intent? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        resultCode = intent?.getIntExtra("resultCode", 0) ?: 0
        resultData = intent?.getParcelableExtra("data") ?: return START_NOT_STICKY
        val mpm = getSystemService(MediaProjectionManager::class.java)
        mediaProjection = mpm.getMediaProjection(resultCode, resultData)
        val metrics = resources.displayMetrics
        imageReader = ImageReader.newInstance(metrics.widthPixels, metrics.heightPixels, PixelFormat.RGBA_8888, 2)
        virtualDisplay = mediaProjection?.createVirtualDisplay(
            "screen", metrics.widthPixels, metrics.heightPixels, metrics.densityDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            imageReader?.surface, null, null
        )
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
            tvStatus.text = "Старт"
            stockfish = StockfishEngine(this)
            stockfish.start()
            botLoop = BotLoop(
                splitter, m, stockfish,
                capture = { ScreenCaptureService.instance?.capture() },
                tap = { x, y -> ChessAccessibilityService.instance?.tap(x, y) }
            )
            botLoop?.start()
        }

        btnStop.setOnClickListener {
            botLoop?.stop()
            stockfish.stop()
            tvStatus.text = "Остановлено"
        }
    }
}
KT

cat << 'XML' > app/src/main/AndroidManifest.xml
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />

    <application
        android:allowBackup="true"
        android:label="ChessBot"
        android:theme="@style/Theme.ChessBot">

        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <service
            android:name=".ChessAccessibilityService"
            android:exported="false"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/accessibility_service_config" />
        </service>

        <service
            android:name=".ScreenCaptureService"
            android:exported="false"
            android:foregroundServiceType="mediaProjection" />
    </application>
</manifest>
XML

echo "[+] v8 применён"
