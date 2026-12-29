package com.gema.gema

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.ExifInterface
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

private const val MAX_IMAGE_BYTES = 25L * 1024 * 1024

// Dart cuts to its own limit; this only bounds what crosses the channel.
private const val MAX_TEXT_CHARS = 2000
private const val CONSUMED = "com.gema.gema.SHARE_CONSUMED"

// Formats the Dart image package decodes.
private val DART_FORMATS = setOf("image/jpeg", "image/png", "image/webp", "image/gif")

/** Receives "share with GEMA". Dart asks for the content with `take`. */
class MainActivity : FlutterActivity() {
    // Process-wide, so a recreated Activity neither loses nor repeats a share.
    private companion object {
        val pending = mutableListOf<Map<String, String>>() // main thread only
        val io = Executors.newSingleThreadExecutor()
        val main = Handler(Looper.getMainLooper())
        var channel: MethodChannel? = null

        fun deliver(item: Map<String, String>) {
            pending.add(item)
            channel?.invokeMethod("available", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gema/share").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "take") {
                    result.success(pending.toList())
                    pending.clear()
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // With saved state the Activity is being recreated: already handled.
        if (savedInstanceState == null) receiveShare(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receiveShare(intent)
    }

    // Everything in the intent comes from another app and is untrusted.
    private fun receiveShare(intent: Intent) {
        if (intent.action != Intent.ACTION_SEND) return
        // Reopening from recents replays the original intent.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        try {
            if (intent.getBooleanExtra(CONSUMED, false)) return
            intent.putExtra(CONSUMED, true)
            val type = intent.type ?: return
            if (type.startsWith("image/")) {
                @Suppress("DEPRECATION")
                val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                receiveImage(uri)
            } else if (type == "text/plain") {
                val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT) ?: return
                deliver(mapOf("type" to "text", "text" to text.toString().take(MAX_TEXT_CHARS)))
            }
        } catch (e: RuntimeException) {
            // Malformed extras fail on unparcelling.
            deliver(mapOf("type" to "imageError"))
        }
    }

    private fun receiveImage(uri: Uri?) {
        val context = applicationContext
        io.execute {
            val file = try {
                uri?.let { copyToCache(context, it) }
            } catch (e: Throwable) {
                null // unreadable, too large or not an image
            }
            main.post {
                deliver(
                    if (file == null) mapOf("type" to "imageError")
                    else mapOf("type" to "image", "path" to file.absolutePath),
                )
            }
        }
    }

    private fun copyToCache(context: Context, uri: Uri): File {
        require(uri.scheme == ContentResolver.SCHEME_CONTENT)
        // Never read our own providers on behalf of another app.
        val authority = requireNotNull(uri.authority).substringAfterLast('@')
        require(!authority.startsWith(context.packageName))
        val mime = requireNotNull(context.contentResolver.getType(uri))
        require(mime.startsWith("image/"))

        val dir = File(context.cacheDir, "shared").apply { mkdirs() }
        // Name chosen here: the provider's display name is never used.
        val file = File(dir, "share_${UUID.randomUUID()}.jpg")
        try {
            requireNotNull(context.contentResolver.openInputStream(uri)).use { input ->
                file.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        total += read
                        require(total <= MAX_IMAGE_BYTES)
                        output.write(buffer, 0, read)
                    }
                }
            }
            if (mime !in DART_FORMATS) toJpeg(file)
        } catch (e: Throwable) {
            file.delete()
            throw e
        }
        return file
    }

    // HEIC and the like: convert, keeping the date the photo was taken.
    private fun toJpeg(file: File) {
        val takenAt = ExifInterface(file.path).getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL)
        val bitmap = requireNotNull(BitmapFactory.decodeFile(file.path))
        file.outputStream().use { require(bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it)) }
        bitmap.recycle()
        if (takenAt != null) {
            ExifInterface(file.path).apply {
                setAttribute(ExifInterface.TAG_DATETIME_ORIGINAL, takenAt)
                saveAttributes()
            }
        }
    }
}
