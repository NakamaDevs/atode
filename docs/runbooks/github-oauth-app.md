# GitHub OAuth apps for Atode

Register each app under the NakamaDevs organization so the GitHub sign-in screen
identifies NakamaDevs as the owner. Open the [organization registration form](https://github.com/organizations/NakamaDevs/settings/applications/new).

Run `mise run oauth:app -- production` from the repository to print the values
and open the form. For a new app, add a named table to
[deploy/oauth-apps.toml](../../deploy/oauth-apps.toml) and document its values here.

## Atode production

| Field | Value |
| --- | --- |
| Helper name | `production` |
| Application name | Atode |
| Homepage URL | `https://atode.nakamadevs.com` |
| Application description | Read-later app: save links and read them later. |
| Authorization callback URL (Redirect URI) | `https://atode.nakamadevs.com/auth/github/callback`, and `https://atode-hdd.exe.xyz/auth/github/callback` until the old name goes (#31) |
| Enable Device Flow | Unchecked |

## Fill in the form with computer use

1. Find the existing **New OAuth Application** tab in the owner's browser.
   Check that the address is the NakamaDevs registration URL above.
   If the tab is missing, open that URL in the owner's browser.
2. Stop and hand control to the owner if GitHub asks for sudo mode, a password,
   or two-factor authentication.
3. Click **Application name** and paste the value from the table. Repeat for
   **Homepage URL** and **Application description**.
4. Click the existing **Redirect URI** field under **Redirect URIs** and paste
   the callback URL. Leave **Enable Device Flow** unchecked for production.
5. Read back the four fields and confirm the Device Flow checkbox is unchecked.
   Stop before **Register application**. Leave the form open and tell the owner
   it is ready for review.
6. The owner reviews and clicks **Register application**. Only the owner may
   click **Generate a new client secret**. The agent must never view, copy, or
   capture the secret.
7. `mise run oauth:app` prints each `Extra callback URL`. After the app
   exists, the owner adds each one as another redirect URI on the app's page.
   While the old name works, a rollback to a release with the old `publicHost`
   needs the extra callback (#31).

## Send the credentials to the production VM

The owner takes the **Client ID** and generates the secret in the app's
**General** settings. Use a private terminal with session recording disabled.
Keep both values out of chat, the repository, screenshots, and logs.

Run this command after the VM setup creates `atode/shared`. For an existing
file, confirm its permissions are mode 600 before replacing its contents.

```sh
ssh -t atode-hdd.exe.xyz 'umask 077 && stty -echo && cat >atode/shared/github-oauth.env; stty echo'
```

With echo disabled, paste these two lines with the actual values in place of the
ellipses. End the second line with a newline, then press Control-D.

```dotenv
SERVERPOD_PASSWORD_githubClientId=...
SERVERPOD_PASSWORD_githubClientSecret=...
```

Recreate the server container to load the file and test a fresh GitHub sign-in.
Use the commands in the [deployment guide](../deployment.md#accounts-and-sign-in).

## Rotate the secret

1. The owner opens the app's **General** settings and generates a new client secret.
2. Transfer both values with the SSH procedure above. Use the same client ID.
3. Recreate the server container and test a fresh GitHub sign-in.
4. After sign-in works, the owner deletes the old secret in GitHub.

## Delete an app

1. Confirm that no deployment still uses the app. If replacing it, test sign-in
   with the replacement first.
2. The owner opens the app from the [NakamaDevs OAuth Apps list](https://github.com/organizations/NakamaDevs/settings/applications).
3. Select **Advanced**, click **Delete application**, and confirm with
   **Delete this OAuth Application**. Existing authorization for that app ends.
   [GitHub deletion instructions](https://docs.github.com/en/apps/oauth-apps/maintaining-oauth-apps/deleting-an-oauth-app)
4. Remove the retired credentials from the VM and remove the retired app entry
   from the values file and this runbook.
