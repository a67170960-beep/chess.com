#!/data/data/com.termux/files/usr/bin/bash
set -e

mkdir -p .github/workflows
mkdir -p app/src/main/java/com/void/chessbot
mkdir -p app/src/main/res/layout
mkdir -p app/src/main/res/values
mkdir -p app/src/main/res/xml
mkdir -p app/src/main/assets

cat << 'YAML' > .github/workflows/build.yml
name: Build ChessBot APK

on:
  workflow_dispatch:
  push:
    branches: [ main ]

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Set up JDK 17
        uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - name: Grant execute permission for gradlew
        run: chmod +x gradlew || true
      - name: Build debug APK
        run: ./gradlew assembleDebug
      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: chessbot-debug
          path: app/build/outputs/apk/debug/app-debug.apk
YAML

cat << 'KTS' > settings.gradle.kts
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "ChessBot"
include(":app")
KTS

cat << 'KTS' > build.gradle.kts
plugins {
    id("com.android.application") version "8.5.0" apply false
    id("org.jetbrains.kotlin.android") version "1.9.24" apply false
}
KTS

cat << 'KTS' > app/build.gradle.kts
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.void.chessbot"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.void.chessbot"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("com.google.android.material:material:1.12.0")
    implementation("androidx.constraintlayout:constraintlayout:2.1.4")
}
KTS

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

cat << 'XML' > app/src/main/res/xml/accessibility_service_config.xml
<?xml version="1.0" encoding="utf-8"?>
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:accessibilityEventTypes="typeAllMask"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:canPerformGestures="true"
    android:canRetrieveWindowContent="true"
    android:notificationTimeout="100" />
XML

cat << 'XML' > app/src/main/res/layout/activity_main.xml
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:orientation="vertical"
    android:padding="16dp"
    android:background="#0b0e14">

    <TextView
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:text="ChessBot"
        android:textColor="#7aa2f7"
        android:textSize="24sp"
        android:textStyle="bold"
        android:paddingBottom="12dp"/>

    <Button
        android:id="@+id/btnCalibrate"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:text="1. Калибровка доски"
        android:backgroundTint="#7aa2f7"
        android:textColor="#0b0e14"/>

    <Button
        android:id="@+id/btnStart"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="8dp"
        android:text="2. Старт"
        android:backgroundTint="#9ece6a"
        android:textColor="#0b0e14"/>

    <Button
        android:id="@+id/btnStop"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="8dp"
        android:text="Стоп"
        android:backgroundTint="#f7768e"
        android:textColor="#0b0e14"/>

    <TextView
        android:id="@+id/tvStatus"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="16dp"
        android:text="Готов"
        android:textColor="#d7dae0"
        android:textSize="14sp"/>

    <TextView
        android:id="@+id/tvMove"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="8dp"
        android:text="Ход: —"
        android:textColor="#9ece6a"
        android:textSize="18sp"
        android:textStyle="bold"/>
</LinearLayout>
XML

cat << 'XML' > app/src/main/res/values/strings.xml
<resources>
    <string name="app_name">ChessBot</string>
</resources>
XML

cat << 'XML' > app/src/main/res/values/themes.xml
<resources>
    <style name="Theme.ChessBot" parent="Theme.Material3.Dark.NoActionBar">
        <item name="android:statusBarColor">#0b0e14</item>
        <item name="android:navigationBarColor">#0b0e14</item>
        <item name="android:windowBackground">#0b0e14</item>
    </style>
</resources>
XML

cat << 'KT' > app/src/main/java/com/void/chessbot/BoardOverlayView.kt
package com.void.chessbot

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.view.MotionEvent
import android.view.View

class BoardOverlayView(context: Context) : View(context) {
    private val points = mutableListOf<Pair<Float, Float>>()
    private val paint = Paint().apply {
        color = Color.RED
        strokeWidth = 6f
        style = Paint.Style.STROKE
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        points.forEachIndexed { i, (x, y) ->
            canvas.drawCircle(x, y, 24f, paint)
            canvas.drawText("${'A' + (i % 8)}${8 - i / 8}", x + 28f, y + 8f, Paint().apply {
                color = Color.WHITE
                textSize = 36f
            })
        }
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (event.action == MotionEvent.ACTION_UP) {
            points.add(event.x to event.y)
            if (points.size > 64) points.removeAt(0)
            invalidate()
        }
        return true
    }

    fun getPoints(): List<Pair<Float, Float>> = points
}
KT

cat << 'KT' > app/src/main/java/com/void/chessbot/ChessAccessibilityService.kt
package com.void.chessbot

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
            .addStroke(GestureDescription.StrokeDescription(path, 0, 100))
            .build()
        dispatchGesture(gesture, null, null)
    }

    companion object {
        var instance: ChessAccessibilityService? = null
    }
}
KT

cat << 'KT' > app/src/main/java/com/void/chessbot/ScreenCaptureService.kt
package com.void.chessbot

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

cat << 'KT' > app/src/main/java/com/void/chessbot/StockfishEngine.kt
package com.void.chessbot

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

cat << 'KT' > app/src/main/java/com/void/chessbot/MainActivity.kt
package com.void.chessbot

import android.content.Intent
import android.media.projection.MediaProjectionManager
import android.os.Bundle
import android.widget.Button
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity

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
            tvStatus.text = "Калибровка: тапни 64 клетки"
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

cat << 'TXT' > README.md
# ChessBot

Android-приложение для шахматного бота.

## Сборка

1. Залей репозиторий на GitHub.
2. Зайди в Actions → Build ChessBot APK → Run workflow.
3. Скачай артефакт `chessbot-debug` — это APK.
TXT

echo "[+] файлы созданы"
