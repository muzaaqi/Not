package id.my.muzone.not_mobile

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PersistableBundle
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var intentChannel: MethodChannel? = null
    private var pendingCapturePayload: Map<String, String?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = captureIncomingIntent(intent)
        if (payload != null) {
            intentChannel?.invokeMethod("onIncomingIntent", payload)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SENSITIVE_CLIPBOARD_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method != "copySensitive") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val text = call.argument<String>("text")
            if (text == null) {
                result.error("INVALID_ARGS", "Missing text argument", null)
                return@setMethodCallHandler
            }
            val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            val clip = ClipData.newPlainText("API key", text)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                clip.description.extras = PersistableBundle().apply {
                    putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
                }
            }
            clipboard.setPrimaryClip(clip)
            result.success(true)
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SHARE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method != "shareText") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val text = call.argument<String>("text")
            if (text.isNullOrBlank()) {
                result.error("INVALID_ARGS", "Missing text argument", null)
                return@setMethodCallHandler
            }
            val subject = call.argument<String>("subject")
            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
                if (!subject.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                }
            }
            startActivity(Intent.createChooser(shareIntent, subject))
            result.success(true)
        }

        intentChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            INTENTS_CHANNEL,
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumePendingIntent" -> {
                        val payload = pendingCapturePayload
                        pendingCapturePayload = null
                        result.success(payload)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        registerAppUpdateChannel(flutterEngine)
    }

    private val updateExecutor = Executors.newSingleThreadExecutor()

    override fun onDestroy() {
        updateExecutor.shutdown()
        super.onDestroy()
    }

    private fun registerAppUpdateChannel(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_UPDATE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAppVersion" -> handleGetAppVersion(result)
                "canRequestPackageInstalls" -> {
                    val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                        packageManager.canRequestPackageInstalls()
                    result.success(allowed)
                }
                "openUnknownSourcesSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val settingsIntent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName"),
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(settingsIntent)
                    }
                    result.success(true)
                }
                "installApk" -> handleInstallApk(call, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun handleGetAppVersion(result: MethodChannel.Result) {
        try {
            val packageInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }
            val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                packageInfo.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                packageInfo.versionCode.toLong()
            }
            result.success(
                mapOf(
                    "versionName" to (packageInfo.versionName ?: "0.0.0"),
                    "versionCode" to versionCode,
                ),
            )
        } catch (error: Exception) {
            result.error("VERSION_FAILED", error.message ?: "Failed to read app version", null)
        }
    }

    private fun handleInstallApk(
        call: io.flutter.plugin.common.MethodCall,
        result: MethodChannel.Result,
    ) {
        val filePath = call.argument<String>("filePath")
        val rawExpectedSha256 = call.argument<String>("expectedSha256")?.trim()?.lowercase()
        if (filePath.isNullOrBlank()) {
            result.error("INVALID_ARGS", "Missing filePath argument", null)
            return
        }
        if (rawExpectedSha256.isNullOrBlank() || !SHA256_HEX_REGEX.matches(rawExpectedSha256)) {
            result.error("MISSING_CHECKSUM", "Missing or invalid SHA-256 digest", null)
            return
        }
        val updatesDir = File(cacheDir, "updates").canonicalFile
        val apkFile = File(filePath).canonicalFile
        if (!apkFile.path.startsWith(updatesDir.path + File.separator)) {
            result.error("INVALID_PATH", "APK path must stay inside updates cache", null)
            return
        }
        if (!apkFile.isFile) {
            result.error("FILE_NOT_FOUND", "APK file not found", null)
            return
        }
        updateExecutor.execute {
            try {
                val actualSha256 = computeSha256Hex(apkFile)
                if (actualSha256 != rawExpectedSha256) {
                    apkFile.delete()
                    runOnUiThread {
                        result.error("CHECKSUM_MISMATCH", "SHA-256 verification failed", null)
                    }
                    return@execute
                }
                val apkUri = FileProvider.getUriForFile(
                    this,
                    "$packageName.fileprovider",
                    apkFile,
                )
                val installIntent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(apkUri, "application/vnd.android.package-archive")
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                runOnUiThread {
                    try {
                        startActivity(installIntent)
                        result.success(true)
                    } catch (error: Exception) {
                        result.error("INSTALL_FAILED", error.message ?: "Failed to launch installer", null)
                    }
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("INSTALL_FAILED", error.message ?: "Failed to verify APK", null)
                }
            }
        }
    }

    private fun computeSha256Hex(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(8192)
        FileInputStream(file).use { inputStream ->
            while (true) {
                val readCount = inputStream.read(buffer)
                if (readCount <= 0) {
                    break
                }
                digest.update(buffer, 0, readCount)
            }
        }
        return digest.digest().joinToString("") { byteValue -> "%02x".format(byteValue) }
    }

    private fun captureIncomingIntent(intent: Intent?): Map<String, String?>? {
        if (intent == null) {
            return null
        }
        val payload = when (intent.action) {
            Intent.ACTION_SEND -> {
                if (intent.type != "text/plain") {
                    return null
                }
                val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return null
                val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)
                mapOf(
                    "action" to "send_text",
                    "text" to text,
                    "subject" to subject,
                )
            }
            ACTION_QUICK_CAPTURE -> {
                mapOf(
                    "action" to "quick_capture",
                    "text" to null,
                    "subject" to null,
                )
            }
            else -> null
        } ?: return null
        pendingCapturePayload = payload
        return payload
    }

    companion object {
        const val ACTION_QUICK_CAPTURE = "id.my.muzone.not_mobile.ACTION_QUICK_CAPTURE"
        private const val SENSITIVE_CLIPBOARD_CHANNEL =
            "id.my.muzone.not_mobile/sensitive_clipboard"
        private const val SHARE_CHANNEL = "id.my.muzone.not_mobile/share"
        private const val INTENTS_CHANNEL = "id.my.muzone.not_mobile/intents"
        private const val APP_UPDATE_CHANNEL = "id.my.muzone.not_mobile/app_update"
        private val SHA256_HEX_REGEX = Regex("^[0-9a-f]{64}$")
    }
}
