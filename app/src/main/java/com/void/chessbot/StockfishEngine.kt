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
