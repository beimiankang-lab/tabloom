package com.tabloom.app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

/** Bridges the Flutter transport to [AudioEngine]. */
class TabloomAudioPlugin(private val engine: AudioEngine) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "com.tabloom.app/audio").setMethodCallHandler(this)
        EventChannel(messenger, "com.tabloom.app/audio_events").setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        engine.setEventSink(events)
    }

    override fun onCancel(arguments: Any?) {
        engine.setEventSink(null)
    }

    @Suppress("UNCHECKED_CAST")
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "ping" -> result.success(true)
                "configure" -> {
                    val args = call.arguments as? Map<*, *>
                    if (args != null) engine.configure(args)
                    result.success(null)
                }
                "play" -> {
                    val args = call.arguments as? Map<*, *>
                    val tick = (args?.get("tick") as? Number)?.toDouble() ?: 0.0
                    engine.play(tick)
                    result.success(null)
                }
                "pause" -> {
                    engine.pause()
                    result.success(null)
                }
                "stop" -> {
                    engine.stop()
                    result.success(null)
                }
                "startMetronome" -> {
                    val args = call.arguments as? Map<*, *>
                    if (args != null) engine.startMetronome(args)
                    result.success(null)
                }
                "stopMetronome" -> {
                    engine.stop()
                    result.success(null)
                }
                "setMetronome" -> {
                    val args = call.arguments as? Map<*, *>
                    engine.setMetronome(args?.get("enabled") == true)
                    result.success(null)
                }
                "setVolume" -> {
                    val args = call.arguments as? Map<*, *>
                    engine.setVolume((args?.get("volume") as? Number)?.toDouble() ?: 0.78)
                    result.success(null)
                }
                "preview" -> {
                    val args = call.arguments as? Map<*, *>
                    val raw = args?.get("midis") as? List<*> ?: emptyList<Any>()
                    val midis = raw.mapNotNull { (it as? Number)?.toInt() }
                    engine.preview(midis, (args?.get("timbre") as? String) ?: "steel")
                    result.success(null)
                }
                "click" -> {
                    val args = call.arguments as? Map<*, *>
                    engine.click(args?.get("accent") == true)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Throwable) {
            result.error("AUDIO_ERROR", e.message ?: "Audio engine failure", null)
        }
    }
}

/** Rasterises local PDF pages with the platform PdfRenderer, on-device. */
class PdfPlugin(private val context: Context) : MethodChannel.MethodCallHandler {

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "com.tabloom.app/docs").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pageCount" -> {
                val path = (call.arguments as? Map<*, *>)?.get("path") as? String
                if (path.isNullOrBlank()) {
                    result.error("BAD_ARGS", "缺少 PDF 路径", null)
                    return
                }
                try {
                    openPdf(path).use { renderer -> result.success(renderer.pageCount) }
                } catch (e: Throwable) {
                    result.error("PDF_ERROR", e.message ?: "Cannot open PDF", null)
                }
            }
            "renderPdfPage" -> {
                val args = call.arguments as? Map<*, *>
                val path = args?.get("path") as? String
                val index = (args?.get("pageIndex") as? Number)?.toInt() ?: -1
                val width = (args?.get("width") as? Number)?.toInt() ?: 1700
                if (path.isNullOrBlank()) {
                    result.error("BAD_ARGS", "缺少 PDF 路径", null)
                    return
                }
                try {
                    result.success(renderPage(path, index, width))
                } catch (e: Throwable) {
                    result.error("PDF_ERROR", e.message ?: "Cannot render PDF page", null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun openPdf(path: String): PdfRenderer {
        val file = File(path)
        if (!file.exists()) throw IllegalArgumentException("找不到 PDF 文件")
        val pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
        return PdfRenderer(pfd)
    }

    private fun renderPage(path: String, index: Int, requestedWidth: Int): String {
        openPdf(path).use { renderer ->
            if (index < 0 || index >= renderer.pageCount) {
                throw IllegalArgumentException("页码超出范围")
            }
            renderer.openPage(index).use { page ->
                val width = requestedWidth.coerceIn(640, 3000)
                val height = (width.toFloat() * page.height / page.width.toFloat()).toInt().coerceAtLeast(1)
                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                bitmap.eraseColor(Color.WHITE)
                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                val dir = File(context.cacheDir, "tabloom-pdf").apply { mkdirs() }
                val out = File(dir, "page_${index + 1}_${File(path).name.hashCode()}.png")
                FileOutputStream(out).use { stream ->
                    if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)) {
                        throw IllegalStateException("无法编码页面图像")
                    }
                }
                bitmap.recycle()
                return out.absolutePath
            }
        }
    }
}
