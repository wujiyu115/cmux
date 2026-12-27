package com.hhoa.teampilot

import java.io.IOException
import java.io.InputStream
import java.io.OutputStream

/**
 * Applies the same "minimal safe filename" rules the Dart side applies, because
 * the platform channel is an IPC boundary and a filename arriving here is
 * untrusted input even when our own Dart code produced it.
 *
 * Rejects rather than rewrites: a name that needs sanitising is a bug or an
 * attack, and silently publishing a different name would hide both.
 */
internal fun validateDownloadFilename(raw: String): String {
    val name = raw
    if (name.isEmpty() || name.length > MAX_FILENAME_LENGTH || name.toByteArray(Charsets.UTF_8).size > 255) {
        throw DownloadFailure("invalid_filename", "filename length is out of range")
    }
    if (name == "." || name == ".." || name.startsWith(".")) {
        throw DownloadFailure("invalid_filename", "filename must not be hidden or relative")
    }
    if (name.endsWith(".") || name.endsWith(" ")) {
        throw DownloadFailure("invalid_filename", "filename must not end with a dot or space")
    }
    var meaningful = false
    for (ch in name) {
        when {
            ch == '/' || ch == '\\' -> throw DownloadFailure(
                "invalid_filename",
                "filename must not contain path separators",
            )
            ch == '\u0000' || ch.code < 0x20 || ch.code == 0x7f -> throw DownloadFailure(
                "invalid_filename",
                "filename must not contain control characters",
            )
            ch != ' ' -> meaningful = true
        }
    }
    if (!meaningful) {
        throw DownloadFailure("invalid_filename", "filename must not be blank")
    }
    return name
}

/** Failure carrying a stable code back to the Dart caller. */
internal class DownloadFailure(val code: String, message: String) : Exception(message)

/**
 * Streams [source] into [out] through a fixed-size buffer so publishing a
 * multi-gigabyte download costs the same memory as publishing a text file.
 */
internal fun copyStreaming(source: java.io.File, out: OutputStream) {
    source.inputStream().use { input -> copyStreaming(input, out) }
}

internal fun copyStreaming(input: InputStream, out: OutputStream) {
    val buffer = ByteArray(COPY_BUFFER_BYTES)
    while (true) {
        val read = input.read(buffer)
        if (read < 0) break
        out.write(buffer, 0, read)
    }
    out.flush()
}

/**
 * First unused file for [name] in [directory], suffixing `-1`, `-2`, … before
 * the extension. [File.createNewFile] is the check: it fails atomically when
 * the name is already taken, which is what stops us from clobbering an existing
 * file *and* from following a pre-planted symlink.
 */
internal fun claimUniqueFile(directory: java.io.File, name: String): java.io.File {
    val dot = name.lastIndexOf('.')
    val hasExtension = dot > 0 && dot < name.length - 1
    val stem = if (hasExtension) name.substring(0, dot) else name
    val extension = if (hasExtension) name.substring(dot) else ""
    for (attempt in 0 until MAX_UNIQUE_ATTEMPTS) {
        val candidateName = if (attempt == 0) name else "$stem-$attempt$extension"
        val candidate = java.io.File(directory, candidateName)
        try {
            if (candidate.createNewFile()) return candidate
        } catch (ignored: IOException) {
            // Directory vanished or name is unusable; report below if we run out.
        }
    }
    throw DownloadFailure("publish_failed", "no free destination name for $name")
}

internal const val MAX_FILENAME_LENGTH = 120
internal const val MAX_UNIQUE_ATTEMPTS = 200
internal const val COPY_BUFFER_BYTES = 64 * 1024
