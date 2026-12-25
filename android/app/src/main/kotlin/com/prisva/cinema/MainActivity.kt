package com.prisva.cinema

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.ParcelFileDescriptor
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val EXTERNAL_PLAYER_CHANNEL = "com.prisva.prisva/external_player"
        private const val MEDIA_FD_CHANNEL = "com.prisva.prisva/media_fd"
    }

    private val openContentFds = mutableMapOf<Int, ParcelFileDescriptor>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EXTERNAL_PLAYER_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openExternalVideo" -> {
                    val uriString = call.argument<String>("uri") ?: ""
                    val title = call.argument<String>("title") ?: "Prisva Video"
                    result.success(launchExternalVideo(uriString, title))
                }
                "canOpenExternalVideo" -> {
                    result.success(hasExternalVideoPlayer())
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MEDIA_FD_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openContentFd" -> {
                    val uriString = call.argument<String>("uri") ?: ""
                    result.success(openContentFd(uriString))
                }
                "closeFd" -> {
                    val fd = call.argument<Int>("fd")
                    if (fd != null) {
                        closeContentFd(fd)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        openContentFds.values.forEach { runCatching { it.close() } }
        openContentFds.clear()
        super.onDestroy()
    }

    private fun openContentFd(rawUri: String): Int? {
        if (rawUri.isBlank()) return null
        return try {
            val uri = Uri.parse(rawUri.trim())
            if (!uri.scheme.equals("content", ignoreCase = true)) return null
            if (openContentFds.size >= 16) {
                val oldestKey = openContentFds.keys.firstOrNull()
                if (oldestKey != null) closeContentFd(oldestKey)
            }
            val pfd = contentResolver.openFileDescriptor(uri, "r") ?: return null
            val fd = pfd.fd
            openContentFds[fd] = pfd
            fd
        } catch (_: Exception) {
            null
        }
    }

    private fun closeContentFd(fd: Int) {
        openContentFds.remove(fd)?.let { pfd ->
            runCatching { pfd.close() }
        }
    }

    private fun hasExternalVideoPlayer(): Boolean {
        val probeIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(Uri.parse("https://example.com/probe.m3u8"), "video/*")
        }
        val matches = packageManager.queryIntentActivities(
            probeIntent,
            PackageManager.MATCH_DEFAULT_ONLY
        )
        return matches.isNotEmpty()
    }

    private fun isWithinAllowedDir(candidate: File, allowedRoot: File): Boolean {
        val rootPath = allowedRoot.canonicalPath
        val filePath = candidate.canonicalPath
        return filePath.startsWith("$rootPath${File.separator}")
    }

    private fun isSafeExternalMediaUri(uri: Uri): Boolean {
        val scheme = uri.scheme?.lowercase() ?: return false
        val host = uri.host?.lowercase() ?: ""
        if (host.isEmpty() || !uri.userInfo.isNullOrEmpty()) return false
        if (host == "169.254.169.254" || host == "0.0.0.0") return false
        if (scheme == "https") return true
        if (scheme == "http") {
            return host == "127.0.0.1" ||
                host == "localhost" ||
                host.endsWith(".local") ||
                host.startsWith("10.") ||
                host.startsWith("192.168.") ||
                Regex("^172\\.(1[6-9]|2\\d|3[01])\\.").containsMatchIn(host)
        }
        return false
    }

    private fun launchExternalVideo(rawUri: String, title: String): Boolean {
        if (rawUri.isBlank()) return false
        return try {
            val lower = rawUri.trim().lowercase()
            val targetUri: Uri = if (lower.startsWith("http://") || lower.startsWith("https://")) {
                val parsed = Uri.parse(rawUri.trim())
                if (!isSafeExternalMediaUri(parsed)) return false
                parsed
            } else if (lower.startsWith("content://")) {
                Uri.parse(rawUri.trim())
            } else {
                val parsed = Uri.parse(rawUri.trim())
                if (parsed.scheme != null && parsed.scheme != "file") {
                    return false
                }
                val path = if (lower.startsWith("file://")) {
                    parsed.path ?: return false
                } else {
                    rawUri.trim()
                }
                val file = File(path).canonicalFile
                if (!file.exists() || !file.isFile) return false
                val downloadsDir = File(filesDir, "downloads")
                val pickerCacheDir = File(cacheDir, "file_picker")
                if (!isWithinAllowedDir(file, downloadsDir) && !isWithinAllowedDir(file, pickerCacheDir)) {
                    return false
                }
                FileProvider.getUriForFile(
                    this,
                    "${applicationContext.packageName}.fileprovider",
                    file
                )
            }

            val baseIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(targetUri, "video/*")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                putExtra("title", title)
            }

            // Prefer VLC directly if installed; otherwise open Android system video player chooser.
            val vlcIntent = Intent(baseIntent).apply {
                setPackage("org.videolan.vlc")
            }
            if (vlcIntent.resolveActivity(packageManager) != null) {
                startActivity(vlcIntent)
                return true
            }

            if (baseIntent.resolveActivity(packageManager) != null) {
                startActivity(Intent.createChooser(baseIntent, "Play with"))
                return true
            }
            false
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        } catch (_: IllegalArgumentException) {
            false
        }
    }
}
