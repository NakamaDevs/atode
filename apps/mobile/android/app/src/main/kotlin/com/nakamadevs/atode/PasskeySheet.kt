package com.nakamadevs.atode

import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.PublicKeyCredential
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.GetCredentialProviderConfigurationException
import androidx.credentials.exceptions.GetCredentialUnsupportedException
import androidx.credentials.exceptions.NoCredentialException
import androidx.credentials.exceptions.domerrors.NotAllowedError
import androidx.credentials.exceptions.domerrors.SecurityError
import androidx.credentials.exceptions.publickeycredential.GetPublicKeyCredentialDomException
import java.security.cert.CertificateFactory
import java.security.cert.X509Certificate
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * The passkey sheet of Android (GH22-AC12), through Credential Manager. The
 * relying party comes from the server. Android lets the app use it when
 * `/.well-known/assetlinks.json` of that host names the certificate of this
 * app.
 *
 * Dart gets a code only. The text of an error stays on the device.
 */
internal class PasskeySheet(private val activity: Activity) : PasskeyHost {
    private var showing = false

    override suspend fun signIn(relyingPartyId: String, challenge: String): PasskeyAssertion {
        // One sheet at a time.
        if (showing) throw FlutterError("failed")
        showing = true
        try {
            val option = GetPublicKeyCredentialOption(requestJson(relyingPartyId, challenge))
            val answer = CredentialManager.create(activity)
                .getCredential(activity, GetCredentialRequest(listOf(option)))
            val credential = answer.credential as? PublicKeyCredential
                ?: throw FlutterError("failed")
            return assertion(credential.authenticationResponseJson)
        } catch (error: GetCredentialException) {
            throw FlutterError(code(error))
        } catch (error: JSONException) {
            throw FlutterError("failed")
        } finally {
            showing = false
        }
    }

    private fun requestJson(relyingPartyId: String, challenge: String): String = JSONObject()
        .put("challenge", challenge)
        .put("rpId", relyingPartyId)
        .put("userVerification", "required")
        .put("allowCredentials", JSONArray())
        .toString()

    /** Reads the WebAuthn answer. Its binary values are base64url text. */
    private fun assertion(json: String): PasskeyAssertion {
        val answer = JSONObject(json)
        val response = answer.getJSONObject("response")
        return PasskeyAssertion(
            credentialId = answer.getString("id"),
            clientDataJson = response.getString("clientDataJSON"),
            authenticatorData = response.getString("authenticatorData"),
            signature = response.getString("signature"),
            userHandle =
                if (response.isNull("userHandle")) null else response.getString("userHandle"),
        )
    }

    private fun code(error: GetCredentialException): String = when (error) {
        // With no passkey for the host, Android shows a bar for another
        // device. The person can only close it, and that is a cancel too.
        is GetCredentialCancellationException -> unlessDebug("canceled")
        is NoCredentialException -> unlessDebug("noPasskey")
        is GetCredentialProviderConfigurationException,
        is GetCredentialUnsupportedException,
        -> "unsupported"
        is GetPublicKeyCredentialDomException -> when (error.domError) {
            is SecurityError -> "unverified"
            is NotAllowedError -> unlessDebug("canceled")
            else -> "failed"
        }
        else -> "failed"
    }

    /**
     * [code], or `unverified` in a build with a debug key. `assetlinks.json`
     * does not name such a key, so no passkey can show, and Android does not
     * say why.
     */
    private fun unlessDebug(code: String): String = if (debugSigned()) "unverified" else code

    /** Whether a debug key of the Android tools signed this app. */
    private fun debugSigned(): Boolean = try {
        val signers = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            activity.packageManager
                .getPackageInfo(activity.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                .signingInfo?.apkContentsSigners
        } else {
            @Suppress("DEPRECATION")
            activity.packageManager
                .getPackageInfo(activity.packageName, PackageManager.GET_SIGNATURES)
                .signatures
        }
        val factory = CertificateFactory.getInstance("X.509")
        signers.orEmpty().any {
            val certificate =
                factory.generateCertificate(it.toByteArray().inputStream()) as X509Certificate
            certificate.subjectX500Principal.name.contains("CN=Android Debug")
        }
    } catch (error: Exception) {
        false
    }
}
