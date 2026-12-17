#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/chess-bot-android

# --- build.yml ---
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

# --- gradle.properties ---
cat << 'PROPS' > gradle.properties
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
android.enableJetifier=true
PROPS

# --- BoardSplitter.kt ---
cat << 'KT' > app/src/main/java/com/chess/bot/BoardSplitter.kt
package com.chess.bot

import android.graphics.Bitmap
import android.graphics.Color

class BoardSplitter {
    data class Board(val x: Int, val y: Int, val size: Int)

    // ищем границы доски: по строкам/столбцам, где много тёмных и светлых клеток
    fun findBoard(bmp: Bitmap): Board? {
        val w = bmp.width
        val h = bmp.height
        // ищем квадрат примерно в центре, размером min(w,h)*0.7
        val size = (minOf(w, h) * 0.72).toInt()
        val x = (w - size) / 2
        val y = (h - size) / 2
        return Board(x, y, size)
    }

    fun cutCells(bmp: Bitmap, board: Board): List<Bitmap> {
        val cell = board.size / 8
        val out = ArrayList<Bitmap>(64)
        for (r in 0..7) {
            for (c in 0..7) {
                val x = board.x + c * cell
                val y = board.y + r * cell
                out.add(Bitmap.createBitmap(bmp, x, y, cell, cell))
            }
        }
        return out
    }

    fun cellCenters(board: Board): List<Pair<Int, Int>> {
        val cell = board.size / 8
        val out = ArrayList<Pair<Int, Int>>(64)
        for (r in 0..7) for (c in 0..7) {
            out.add(Pair(board.x + c * cell + cell / 2, board.y + r * cell + cell / 2))
        }
        return out
    }
}
KT

# --- TemplateMatcher.kt ---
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
        // если слишком большое отличие — пустая клетка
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

# --- TemplateExtractor.kt ---
cat << 'KT' > app/src/main/java/com/chess/bot/TemplateExtractor.kt
package com.chess.bot

import android.graphics.Bitmap

class TemplateExtractor {
    // начальная позиция: 8x8, где какие фигуры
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
            if (name.isNotEmpty() && !out.containsKey(name)) {
                out[name] = bmp
            }
        }
        return out
    }
}
KT

# --- MainActivity.kt ---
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
KT

# --- StockfishEngine.kt (без изменений) ---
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

echo "[+] v4 применён"
