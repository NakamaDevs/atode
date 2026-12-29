package com.nakamadevs.atode

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import java.io.File
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * The one activity of the app. It receives `ACTION_SEND` with plain text
 * and writes each share to the [ShareInbox], where Dart reads it on start
 * (V2-AC9), on resume, and after [onNewIntent] (V2-AC10). The file stays
 * until Dart saved the link, also when Android makes the activity again
 * (GH-169).
 *
 * When the phone cannot write the file, the share goes to Dart through
 * Pigeon: [takePendingShare] on start, [ShareReceiver.onShare] later.
 */
class MainActivity : FlutterActivity(), ShareHost, AppHost, LinkHost {
    private val scope = MainScope()
    private val inbox by lazy { ShareInbox(File(inboxFolder())) }
    private val browser by lazy { AuthBrowser(this) }
    private var receiver: ShareReceiver? = null

    /** A share that is not in the inbox, because the write failed. */
    private var pending: SharedItem? = null

    /** True after Dart took the pending share: Dart is ready for more. */
    private var dartReady = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // A re-creation has saved state: the first activity wrote its share
        // to the inbox. A start from the recent apps repeats an old intent.
        val fromHistory =
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) {
            sharedItem(intent)?.let {
                if (!inbox.write(it)) pending = it
                // The log names the path, never the shared text (GH18-AC1).
                Log.i(TAG, "share: cold start")
            }
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        ShareHost.setUp(messenger, this)
        AppHost.setUp(messenger, this)
        LinkHost.setUp(messenger, this)
        PasskeyHost.setUp(messenger, PasskeySheet(this))
        WebAuthHost.setUp(messenger, browser)
        receiver = ShareReceiver(messenger)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val item = sharedItem(intent) ?: return
        Log.i(TAG, "share: onNewIntent")
        val written = inbox.write(item)
        val target = receiver
        if (!dartReady || target == null) {
            // Dart has not asked yet: it reads the inbox when it starts.
            if (!written) pending = item
            return
        }
        scope.launch {
            try {
                // An item with no data tells Dart to read the inbox. In
                // split screen, Flutter reports a resume only when the
                // window also has the focus.
                target.onShare(if (written) SharedItem() else item)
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

    override fun inboxFolder(): String = File(filesDir, "inbox").path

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

    /**
     * The apps that open an `https` link, for the swipe to the right on a
     * saved link (GH-85). The `<queries>` entry of the manifest lets
     * Android 11 and later list them. Dart puts Chrome first.
     */
    override fun browsers(): List<WebBrowser> {
        val probe = Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com"))
            .addCategory(Intent.CATEGORY_BROWSABLE)
        val found = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.queryIntentActivities(
                probe,
                PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_ALL.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.queryIntentActivities(probe, PackageManager.MATCH_ALL)
        }
        return found
            .map { it.activityInfo }
            .filter { it.packageName != packageName }
            .distinctBy { it.packageName }
            // Each one answered the https probe; Android gives an http link
            // to it with no scheme change.
            .map {
                WebBrowser(it.packageName, it.loadLabel(packageManager).toString(), opensHttp = true)
            }
    }

    /** Opens a saved link in the app with the package [browserId] (GH-85). */
    override suspend fun openIn(browserId: String, url: String): Boolean {
        val uri = Uri.parse(url)
        if (uri.scheme != "http" && uri.scheme != "https") return false
        return try {
            startActivity(
                Intent(Intent.ACTION_VIEW, uri)
                    .addCategory(Intent.CATEGORY_BROWSABLE)
                    .setPackage(browserId),
            )
            true
        } catch (error: ActivityNotFoundException) {
            false
        }
    }

    /** Shows the share sheet of Android for a saved link (GH-85). */
    override fun share(url: String): Boolean {
        val send = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, url)
        return try {
            startActivity(Intent.createChooser(send, null))
            true
        } catch (error: ActivityNotFoundException) {
            false
        }
    }

    @Deprecated("FlutterActivity has no activity result launcher.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (browser.onActivityResult(requestCode, resultCode, data)) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        browser.close()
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
