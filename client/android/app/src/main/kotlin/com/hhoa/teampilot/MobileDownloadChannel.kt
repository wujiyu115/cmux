package com.hhoa.teampilot

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

private const val CHANNEL_NAME = "teampilot/mobile_downloads"

/**
 * Directory under the app cache where the Dart side stages in-progress
 * downloads (`MobileDownloadStore.createPart`). Kept in sync with
 * `mobileDownloadStagingDirName` in
 * `lib/services/pairing/mobile_download_store.dart`.
 */
private const val STAGING_DIR = "teampilot_download_staging"

/**
 * Native half of the paired file-download export.
 *
 * Method `publish` takes `{path, filename}`:
 *  - `path` must be a direct child of the app's download staging directory
 *    ([STAGING_DIR] under the cache dir). Anything else is rejected, so a
 *    malformed or hostile call cannot use this channel to read arbitrary files.
 *  - `filename` is validated with the same rules as Dart ([validateDownloadFilename]).
 *
 * On API 29+ the copy lands in the shared Downloads collection via MediaStore
 * (`IS_PENDING` while writing, deleted on failure, never overwriting because
 * MediaStore dedupes the display name). Older releases fall back to the app's
 * own external downloads directory, which needs no storage permission.
 *
 * The copy runs on a dedicated worker thread and streams through a 64 KiB
 * buffer — nothing here holds a whole file in memory.
 */
class MobileDownloadChannel(
    context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val appContext: Context = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker: ExecutorService = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "teampilot-download").apply { isDaemon = true }
    }
    private val channel = MethodChannel(messenger, CHANNEL_NAME).also {
        it.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        worker.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "publish") {
            result.notImplemented()
            return
        }
        val path = call.argument<String>("path")
        val filename = call.argument<String>("filename")
        if (path == null || filename == null) {
            result.error("invalid_args", "path and filename are required", null)
            return
        }
        worker.execute {
            try {
                val destination = publish(path, filename)
                mainHandler.post { result.success(destination) }
            } catch (failure: DownloadFailure) {
                mainHandler.post { result.error(failure.code, failure.message, null) }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        "publish_failed",
                        error.message ?: error.javaClass.simpleName,
                        null,
                    )
                }
            }
        }
    }

    private fun publish(rawPath: String, rawFilename: String): String {
        val name = validateDownloadFilename(rawFilename)
        val source = resolveStagedPart(rawPath)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            publishToMediaStore(source, name)
        } else {
            publishToAppDownloads(source, name)
        }
    }

    /**
     * Canonicalises the incoming path and requires it to be a regular file
     * directly inside the staging directory. Canonicalisation resolves symlinks,
     * so a link planted inside staging cannot redirect the read elsewhere.
     */
    private fun resolveStagedPart(rawPath: String): File {
        val staging = File(appContext.cacheDir, STAGING_DIR).canonicalFile
        if (rawPath.isEmpty() || rawPath.length > MAX_PATH_LENGTH) {
            throw DownloadFailure("invalid_source", "staged path is out of range")
        }
        val candidate = try {
            File(rawPath).canonicalFile
        } catch (error: IOException) {
            throw DownloadFailure("invalid_source", "staged path is not usable")
        }
        if (candidate.parentFile != staging) {
            throw DownloadFailure(
                "invalid_source",
                "staged part must live in the app download staging directory",
            )
        }
        if (!candidate.isFile) {
            throw DownloadFailure("invalid_source", "staged part is not a file")
        }
        return candidate
    }

    private fun publishToMediaStore(source: File, name: String): String {
        val resolver = appContext.contentResolver
        val pending = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(MediaStore.Downloads.MIME_TYPE, mimeTypeFor(name))
            put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/")
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri: Uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, pending)
            ?: throw DownloadFailure("publish_failed", "could not reserve a Downloads entry")
        var published = false
        try {
            val out = resolver.openOutputStream(uri)
                ?: throw DownloadFailure("publish_failed", "could not open the Downloads entry")
            out.use { stream -> copyStreaming(source, stream) }
            val visible = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
            resolver.update(uri, visible, null, null)
            published = true
            val displayName = displayNameOf(uri, resolver) ?: name
            return "${Environment.DIRECTORY_DOWNLOADS}/$displayName"
        } finally {
            if (!published) {
                // A half-written pending row would linger as a zombie in Downloads.
                runCatching { resolver.delete(uri, null, null) }
            }
        }
    }

    private fun publishToAppDownloads(source: File, name: String): String {
        val base = appContext.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
            ?: File(appContext.filesDir, Environment.DIRECTORY_DOWNLOADS)
        if (!base.isDirectory && !base.mkdirs()) {
            throw DownloadFailure("publish_failed", "could not create the downloads directory")
        }
        val destination = claimUniqueFile(base, name)
        var published = false
        try {
            FileOutputStream(destination).use { out -> copyStreaming(source, out) }
            published = true
            return destination.absolutePath
        } finally {
            if (!published) {
                // We created the file, so removing it cannot touch user data.
                runCatching { destination.delete() }
            }
        }
    }

    private fun displayNameOf(
        uri: Uri,
        resolver: android.content.ContentResolver,
    ): String? {
        val projection = arrayOf(MediaStore.Downloads.DISPLAY_NAME)
        return runCatching {
            resolver.query(uri, projection, null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        }.getOrNull()
    }

    private fun mimeTypeFor(name: String): String {
        val dot = name.lastIndexOf('.')
        val extension = if (dot in 1 until name.length - 1) {
            name.substring(dot + 1).lowercase()
        } else {
            ""
        }
        return if (extension.isEmpty()) {
            "application/octet-stream"
        } else {
            MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
                ?: "application/octet-stream"
        }
    }

    private companion object {
        const val MAX_PATH_LENGTH = 4096
    }
}
