package com.example.eden_bible

import android.content.res.AssetManager
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DATABASE_COPY_CHANNEL,
        )
        channel.setMethodCallHandler { call, result ->
            if (call.method != "copyDatabaseAsset") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val assetPath = call.argument<String>("assetPath")
            val destinationPath = call.argument<String>("destinationPath")
            val expectedSha256 = call.argument<String>("expectedSha256")
            if (assetPath.isNullOrBlank() || destinationPath.isNullOrBlank() ||
                expectedSha256.isNullOrBlank() ||
                !SHA256_PATTERN.matches(expectedSha256)
            ) {
                result.error(
                    "invalid_database_copy_arguments",
                    "The database asset, destination, and expected SHA-256 are required.",
                    null,
                )
                return@setMethodCallHandler
            }

            Thread(
                {
                    try {
                        val copied = copyDatabaseAsset(
                            channel,
                            assetPath,
                            destinationPath,
                            expectedSha256,
                        )
                        mainHandler.post { result.success(copied) }
                    } catch (error: Exception) {
                        mainHandler.post {
                            result.error(
                                "database_copy_failed",
                                error.message ?: "The Bible database could not be copied.",
                                null,
                            )
                        }
                    }
                },
                "eden-bible-database-copy",
            ).start()
        }
    }

    private fun copyDatabaseAsset(
        channel: MethodChannel,
        assetPath: String,
        destinationPath: String,
        expectedSha256: String,
    ): Boolean {
        if ((!assetPath.startsWith("assets/") &&
                !assetPath.startsWith("tools/database_audit/")) ||
            assetPath.split('/').contains("..")
        ) {
            throw IOException("The database asset path is invalid.")
        }

        val destination = File(destinationPath).canonicalFile
        val appDataPath = File(applicationInfo.dataDir).canonicalPath + File.separator
        if (!destination.path.startsWith(appDataPath)) {
            throw IOException("The database destination is outside app storage.")
        }
        val parent = destination.parentFile
            ?: throw IOException("The database destination has no parent directory.")
        if (!parent.exists() && !parent.mkdirs()) {
            throw IOException("The database directory could not be created.")
        }
        if (!parent.isDirectory) {
            throw IOException("The database destination is not a directory.")
        }
        if (destination.exists()) return false

        val temporary = File(parent, "${destination.name}.partial")
        if (temporary.exists() && !temporary.delete()) {
            throw IOException("An incomplete database copy could not be removed.")
        }

        try {
            var bytesCopied = 0L
            val digest = MessageDigest.getInstance("SHA-256")
            assets.open(
                "flutter_assets/$assetPath",
                AssetManager.ACCESS_STREAMING,
            ).use { input ->
                FileOutputStream(temporary).use { fileOutput ->
                    BufferedOutputStream(fileOutput, COPY_BUFFER_BYTES).use { output ->
                        val buffer = ByteArray(COPY_BUFFER_BYTES)
                        var lastReportedBytes = 0L
                        while (true) {
                            val bytesRead = input.read(buffer)
                            if (bytesRead < 0) break
                            output.write(buffer, 0, bytesRead)
                            digest.update(buffer, 0, bytesRead)
                            bytesCopied += bytesRead
                            if (bytesCopied - lastReportedBytes >= COPY_PROGRESS_INTERVAL_BYTES) {
                                reportProgress(channel, bytesCopied)
                                lastReportedBytes = bytesCopied
                            }
                        }
                        output.flush()
                        fileOutput.fd.sync()
                    }
                }
            }
            if (bytesCopied == 0L) {
                throw IOException("The Bible database asset is empty.")
            }
            val copiedSha256 = digest.digest().toHex()
            if (!copiedSha256.equals(expectedSha256, ignoreCase = true)) {
                throw IOException("The Bible database asset failed identity validation.")
            }
            if (destination.exists()) {
                if (!temporary.delete()) {
                    throw IOException("A duplicate database copy could not be removed.")
                }
                return false
            }
            if (!temporary.renameTo(destination)) {
                throw IOException("The completed Bible database could not be installed.")
            }
            reportProgress(channel, bytesCopied)
            return true
        } catch (error: Exception) {
            if (temporary.exists() && !temporary.delete()) {
                error.addSuppressed(IOException("The incomplete database copy could not be removed."))
            }
            throw error
        }
    }

    private fun reportProgress(channel: MethodChannel, bytesCopied: Long) {
        mainHandler.post {
            channel.invokeMethod("copyProgress", bytesCopied)
        }
    }

    private fun ByteArray.toHex(): String =
        joinToString("") { byte -> "%02x".format(byte.toInt() and 0xff) }

    companion object {
        private const val DATABASE_COPY_CHANNEL = "com.example.eden_bible/database_copy"
        private const val COPY_BUFFER_BYTES = 1024 * 1024
        private const val COPY_PROGRESS_INTERVAL_BYTES = 8L * 1024 * 1024
        private val SHA256_PATTERN = Regex("[0-9a-fA-F]{64}")
    }
}
