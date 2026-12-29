package id.my.muzone.not_mobile

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.PersistableBundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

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
    }
}
