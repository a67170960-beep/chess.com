#!/data/data/com.termux/files/usr/bin/bash
set -e

# 1. build.yml с загрузкой stockfish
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
          curl -fL -o app/src/main/assets/stockfish "https://github.com/official-stockfish/Stockfish/releases/download/sf_17/stockfish-android-armv8.tar"
          tar -xf app/src/main/assets/stockfish -C app/src/main/assets/
          find app/src/main/assets -type f -name "stockfish*" -exec chmod +x {} \;
          ls -la app/src/main/assets/

      - name: Build debug APK
        run: gradle assembleDebug --no-daemon

      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: chessbot-debug
          path: app/build/outputs/apk/debug/app-debug.apk
YAML

# 2. gradle.properties (уже есть, но на всякий)
cat << 'PROPS' > gradle.properties
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
android.enableJetifier=true
PROPS

# 3. MainActivity.kt с полным циклом
cat << 'KT' > app/src/main/java/com/chess/bot/MainActivity.kt
package com.chess.bot

import android.content.Intent
import android.media.projection.MediaProjectionManager
import android.os.Bundle
import android.widget.Button
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import java.io.File

class MainActivity : AppCompatActivity() {
    private lateinit var stockfish: StockfishEngine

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
            tvStatus.text = "Калибровка: тапни 64 клетки (A8→H1)"
        }

        btnStart.setOnClickListener {
            tvStatus.text = "Старт"
            startBot(tvStatus, tvMove)
        }

        btnStop.setOnClickListener {
            stockfish.stop()
            tvStatus.text = "Остановлено"
        }
    }

    private fun startBot(tvStatus: TextView, tvMove: TextView) {
        Thread {
            try {
                stockfish = StockfishEngine(this)
                stockfish.start()
                // тест: начальная позиция
                val move = stockfish.getBestMove("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
                runOnUiThread {
                    tvMove.text = "Ход: $move"
                    tvStatus.text = "Готово"
                }
            } catch (e: Exception) {
                runOnUiThread { tvStatus.text = "Ошибка: ${e.message}" }
            }
        }.start()
    }
}
KT

# 4. StockfishEngine.kt (без изменений)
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
        writer?.write("uci\n")
        writer?.flush()
        waitFor("uciok")
        writer?.write("isready\n")
        writer?.flush()
        waitFor("readyok")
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
        writer?.write("quit\n")
        writer?.flush()
        process?.destroy()
    }
}
KT

echo "[+] v2 применён"
