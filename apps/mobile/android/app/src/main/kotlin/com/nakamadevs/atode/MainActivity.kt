package com.nakamadevs.atode

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * The one activity of the app. It receives `ACTION_SEND` with plain text
 * and gives each share to Dart through Pigeon (V2 spec, decision 5):
 * the share that started it through [takePendingShare] (V2-AC9), and each
 * later share through [ShareReceiver.onShare] (V2-AC10).
 */
class MainActivity : FlutterActivity(), ShareHost, AppHost, LinkHost {
    private val scope = MainScope()
    private var receiver: ShareReceiver? = null
    private var pending: SharedItem? = null

    /** True after Dart took the pending share: Dart is ready for more. */
    private var dartReady = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // A re-creation has saved state: its intent was handled before.
        // A start from the recent apps repeats an old intent.
        val fromHistory =
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) {
            pending = sharedItem(intent)
            // The log names the path, never the shared text (GH18-AC1).
            if (pending != null) Log.i(TAG, "share: cold start")
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        ShareHost.setUp(messenger, this)
        AppHost.setUp(messenger, this)
        LinkHost.setUp(messenger, this)
        receiver = ShareReceiver(messenger)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val item = sharedItem(intent) ?: return
        val target = receiver
        if (!dartReady || target == null) {
            // Dart has not asked yet: it takes this one when it starts.
            pending = item
            return
        }
        Log.i(TAG, "share: onNewIntent")
        scope.launch {
            try {
                target.onShare(item)
            } catch (error: FlutterError) {
                // Dart shows its own errors; nothing to add here.
            }
        }
    }

    override fun takePendingShare(): SharedItem? {
        dartReady = true
        val item = pending
        pending = null
        return item
    }

    override fun dataFolder(): String = filesDir.absolutePath

    // Android has no App Group inbox: shares arrive as intents.
    override fun inboxFolder(): String? = null

    /** Opens a saved link in the default browser (GH-85). */
    override suspend fun openExternal(url: String): Boolean {
        val uri = Uri.parse(url)
        if (uri.scheme != "http" && uri.scheme != "https") return false
        return try {
            startActivity(Intent(Intent.ACTION_VIEW, uri))
            true
        } catch (error: ActivityNotFoundException) {
            false
        }
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    private companion object {
        const val TAG = "Atode"
    }

    /** The shared text of a `SEND` `text/plain` intent, or null. */
    private fun sharedItem(intent: Intent?): SharedItem? {
        if (intent?.action != Intent.ACTION_SEND) return null
        if (intent.type?.startsWith("text/") != true) return null
        // EXTRA_TEXT is a CharSequence: an app can share styled text.
        val text =
            intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
                ?: return null
        return SharedItem(
            text = text,
            url = null,
            subject =
                intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT)?.toString(),
        )
    }
}
