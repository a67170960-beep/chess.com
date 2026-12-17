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
