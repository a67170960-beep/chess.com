#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/chess-bot-android

# build.yml
cat << 'YAML' > .github/workflows/build.yml
name: Build ChessBot APK

on:
  workflow_dispatch:
  push:
    branches: [ main ]

jobs:
  build:
    runs-on: ubuntu-latest
    env:
      ANDROID_SDK_ROOT: /usr/local/lib/android/sdk
      ANDROID_HOME: /usr/local/lib/android/sdk
    steps:
      - uses: actions/checkout@v4
      - name: Set up JDK 17
        uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - name: Install Android SDK packages
        run: |
          yes | $ANDROID_SDK_ROOT/cmdline-tools/latest/bin/sdkmanager --licenses || true
          $ANDROID_SDK_ROOT/cmdline-tools/latest/bin/sdkmanager "platforms;android-34" "build-tools;34.0.0" "platform-tools" || true
      - name: Install Gradle 8.7
        run: |
          wget -q https://services.gradle.org/distributions/gradle-8.7-bin.zip
          unzip -q gradle-8.7-bin.zip -d $RUNNER_TEMP
          echo "$RUNNER_TEMP/gradle-8.7/bin" >> $GITHUB_PATH
      - name: Download Stockfish arm64
        run: |
          mkdir -p app/src/main/assets
          curl -fL -o sf.tar "https://github.com/official-stockfish/Stockfish/releases/download/sf_17/stockfish-android-armv8.tar"
          tar -xf sf.tar
          find . -type f -name "stockfish*" -exec cp {} app/src/main/assets/stockfish \;
          chmod +x app/src/main/assets/stockfish
          ls -la app/src/main/assets/
      - name: Build debug APK
        run: gradle assembleDebug --no-daemon
      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: chessbot-debug
          path: app/build/outputs/apk/debug/app-debug.apk
YAML

cat << 'PROPS' > gradle.properties
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
android.enableJetifier=true
PROPS

cat << 'KT' > app/src/main/java/com/chess/bot/BoardSplitter.kt
package com.chess.bot

import android.graphics.Bitmap

class BoardSplitter {
    data class Board(val x: Int, val y: Int, val size: Int)

    fun findBoard(bmp: Bitmap): Board {
        val size = (minOf(bmp.width, bmp.height) * 0.72).toInt()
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

cat << 'KT' > app/src/main/java/com/chess/bot/BoardOverlayView.kt
package com.chess.bot

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.view.View

class BoardOverlayView(context: Context) : View(context) {
    private val paint = Paint().apply {
        color = Color.RED
        strokeWidth = 6f
        style = Paint.Style.STROKE
    }
    var cells: List<Pair<Int, Int>> = emptyList()
        set(value) { field = value; invalidate() }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        cells.forEach { (x, y) -> canvas.drawCircle(x.toFloat(), y.toFloat(), 18f, paint) }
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

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val resultCode = intent?.getIntExtra("resultCode", 0) ?: 0
        val data = intent?.getParcelableExtra<Intent>("data") ?: return START_NOT_STICKY
        val mpm = getSystemService(MediaProjectionManager::class.java)
        mediaProjection = mpm.getMediaProjection(resultCode, data)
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
KT

echo "[+] v5 применён"
