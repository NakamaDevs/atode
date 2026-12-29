package com.nakamadevs.atode

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.verify.domain.DomainVerificationManager
import android.content.pm.verify.domain.DomainVerificationUserState
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.browser.auth.AuthTabIntent
import androidx.browser.customtabs.CustomTabsClient
import kotlinx.coroutines.CompletableDeferred

/**
 * The browser of the GitHub hand-off (GH22-AC14). The redirect goes to
 * `https://<host>/app/oauth/android`, and only this app may get it:
 *
 * - In an Auth Tab, the browser checks `assetlinks.json` of the host, and
 *   gives the redirect to this activity as a result.
 * - In a browser with no Auth Tab, the same intent opens a Custom Tab. Then
 *   the redirect comes through the App Link to [AuthRedirectActivity]. The
 *   app uses this way only when Android 12 or later verified the link. An
 *   older Android can offer the redirect to another app.
 *
 * The redirect holds the one-time code, so no line here logs it.
 */
internal class AuthBrowser(private val activity: Activity) : WebAuthHost {
    /** One open browser. */
    private class Wait(
        val state: String?,
        val host: String,
        val path: String,
        val authTab: Boolean,
        val redirect: CompletableDeferred<String> = CompletableDeferred(),
    )

    private var wait: Wait? = null

    override fun httpsCallbackAvailable(): Boolean {
        val browser = browser() ?: return false
        return CustomTabsClient.isAuthTabSupported(activity, browser) || verifiedHosts().isNotEmpty()
    }

    override suspend fun open(url: String, callbackHost: String, callbackPath: String): String {
        // One browser at a time.
        if (wait != null) throw FlutterError("failed")
        val browser = browser() ?: throw FlutterError("unsupported")
        val authTab = CustomTabsClient.isAuthTabSupported(activity, browser)
        if (!authTab && callbackHost !in verifiedHosts()) throw FlutterError("unverified")

        val start = Uri.parse(url)
        val intent = AuthTabIntent.Builder().build().intent
            .setData(start)
            .setPackage(browser)
            .putExtra(AuthTabIntent.EXTRA_HTTPS_REDIRECT_HOST, callbackHost)
            .putExtra(AuthTabIntent.EXTRA_HTTPS_REDIRECT_PATH, callbackPath)
        val opened = Wait(start.getQueryParameter("state"), callbackHost, callbackPath, authTab)
        wait = opened
        active = this
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST)
            return opened.redirect.await()
        } catch (error: ActivityNotFoundException) {
            throw FlutterError("unsupported")
        } catch (error: SecurityException) {
            // Its text can have the sign-in address, so Dart gets a code only.
            throw FlutterError("failed")
        } finally {
            wait = null
            if (active === this) active = null
        }
    }

    /** The result of the browser. Returns false when it is not ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val opened = wait ?: return true
        val result = AuthTabIntent.AuthenticateUserResultContract().parseResult(resultCode, data)
        val redirect = result.resultUri
        when {
            result.resultCode == AuthTabIntent.RESULT_OK && redirect != null ->
                opened.redirect.complete(redirect.toString())
            result.resultCode == AuthTabIntent.RESULT_CANCELED && !opened.authTab ->
                // A Custom Tab gives this result also when it closes for the
                // App Link. The redirect wins when it comes at that moment.
                activity.window.decorView.postDelayed({ opened.fail("canceled") }, REDIRECT_WAIT_MS)
            result.resultCode == AuthTabIntent.RESULT_CANCELED -> opened.fail("canceled")
            result.resultCode == AuthTabIntent.RESULT_VERIFICATION_FAILED ->
                opened.fail("unverified")
            else -> opened.fail("failed")
        }
        return true
    }

    /** The activity ends, so no result can come. */
    fun close() {
        wait?.fail("canceled")
    }

    /**
     * The App Link opened with [uri]. Any app can start the exported
     * [AuthRedirectActivity], so this takes only the redirect that the open
     * browser waits for. Dart checks the state and the issuer again.
     */
    private fun onAppLink(uri: Uri): Boolean {
        val opened = wait ?: return false
        if (opened.authTab ||
            uri.scheme != "https" ||
            uri.encodedAuthority != opened.host ||
            uri.path != opened.path ||
            opened.state == null ||
            uri.getQueryParameter("state") != opened.state
        ) {
            return false
        }
        opened.redirect.complete(uri.toString())
        // Closes the Custom Tab above the app.
        activity.startActivity(
            Intent(activity, activity.javaClass)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        )
        return true
    }

    /** The default browser, when it has Custom Tabs. */
    private fun browser(): String? = CustomTabsClient.getPackageName(activity, null)

    /** The hosts of the App Link that Android verified for this app. */
    private fun verifiedHosts(): Set<String> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return emptySet()
        val state = try {
            activity.getSystemService(DomainVerificationManager::class.java)
                ?.getDomainVerificationUserState(activity.packageName)
        } catch (error: Exception) {
            null
        }
        if (state == null || !state.isLinkHandlingAllowed) return emptySet()
        return state.hostToStateMap
            .filterValues { it == DomainVerificationUserState.DOMAIN_STATE_VERIFIED }
            .keys
    }

    private fun Wait.fail(code: String) {
        redirect.completeExceptionally(FlutterError(code))
    }

    companion object {
        private const val REQUEST = 0x4748
        private const val REDIRECT_WAIT_MS = 1000L

        /** The browser that waits for a redirect. Main thread only. */
        private var active: AuthBrowser? = null

        /** Gives [uri] to the open browser. False when nothing waits for it. */
        fun redirected(uri: Uri): Boolean = active?.onAppLink(uri) ?: false

        /** Opens the app with no data. */
        fun openApp(context: Context) {
            context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?.let(context::startActivity)
        }
    }
}

/**
 * Gets the App Link `/app/oauth/android` from a browser with no Auth Tab, and
 * closes at once. With no sign-in open, it opens the app and drops the link.
 */
class AuthRedirectActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uri = intent?.data
        if (uri == null || !AuthBrowser.redirected(uri)) AuthBrowser.openApp(this)
        finish()
    }
}
