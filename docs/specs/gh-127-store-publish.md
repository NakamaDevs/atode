# GH-127 spec: publish a release to the Chrome Web Store

Issue: [#127](https://github.com/NakamaDevs/atode/issues/127). Related:
[gh-84-chrome-web-store.md](gh-84-chrome-web-store.md) (the Store ZIP),
[gh-123-static-permission-use.md](gh-123-static-permission-use.md) (static
permission use), and [release-workflow.md](release-workflow.md).

The Google and GitHub pages in this spec were read on 2026-12-22. No request
went to the Store API with a credential. The first real run is the owner's.

## Decisions

1. **A second, manual workflow.** `.github/workflows/store-publish.yml` has
   only `workflow_dispatch`. It runs on `ubuntu-latest`. A run on another
   branch than `main` fails in the first check.
2. **Two jobs.** `check` has no environment and no credential. `publish` waits
   for `check` and for the owner's approval in the `chrome-web-store`
   environment. `publish` downloads the files again and repeats every check
   before its first call, because a release asset can change between the jobs.
3. **Chrome Web Store API v2.** Google stops v1 on 2027-06-30 ([S1]).
4. **No key and no refresh token.** The job signs in with Workload Identity
   Federation. See "Sign-in".
5. **The script uses only the Python standard library.** The workflow adds no
   new action.

## The checks before a Store call (AC2)

`scripts/store_publish.py check` stops on the first group that has a problem:

1. The ref is `refs/heads/main`, and the tag is
   `chrome-extension-v<MAJOR.MINOR.PATCH>`.
2. The tag exists, and its commit is in the history of `main`.
3. The tag has `evidence/<tag>/NOTES.md`.
4. `SHA256SUMS` has exactly one line for the Store ZIP, and the sum is correct.
5. `extension_store.verify_zip` (#84) passes. It refuses a manifest `key` and
   a version that is not the version of the tag.
6. The manifest is equal to `apps/chrome_extension/web/manifest.json` at the
   tag, without `key`.
7. Each permission has a static `chrome.<api>` call in the ZIP (#123).

**What "the permissions of the release evidence" means.** The evidence folder
has no list of permissions that a script can read. The record is
`apps/chrome_extension/store/permissions.json` at the tag. It has the reason
for each permission. Check 5 compares the manifest with that file, not with
the file on the current `main`.

## The API calls (AC3)

`<name>` is `publishers/<publisher ID>/items/demonegdocanclehldpdkjjfacaddibe`.
The host is `https://chromewebstore.googleapis.com`.

| Step | Call | Source |
|---|---|---|
| 1. Read the state | `GET /v2/<name>:fetchStatus` | [S2] |
| 2. Only with `cancel_pending_review` | `POST /v2/<name>:cancelSubmission`, empty body | [S3] |
| 3. Upload | `POST /upload/v2/<name>:upload`, the ZIP is the body | [S4], [S5] |
| 4. Only for `IN_PROGRESS` | `GET /v2/<name>:fetchStatus`, read `lastAsyncUploadState` | [S2], [S5] |
| 5. Submit | `POST /v2/<name>:publish`, JSON with `publishType` and `skipReview: false` | [S6] |
| 6. Report | `GET /v2/<name>:fetchStatus`, read the revision with this version | [S2] |

- `uploadState` is `SUCCEEDED`, `IN_PROGRESS`, `FAILED`, or `NOT_FOUND`
  ([S7]). The text of [S4] also uses the name `UPLOAD_IN_PROGRESS`. The script
  accepts both names. The wait stops after 10 minutes.
- `state` is `PENDING_REVIEW`, `STAGED`, `PUBLISHED`, `PUBLISHED_TO_TESTERS`,
  `REJECTED`, or `CANCELLED` ([S8]). After the submission, the first four are
  good. Every other state is an error.
- Step 6 must show the version of the tag. If not, the run fails.
- An HTTP error, a redirect, an answer that is not JSON, and an unknown state
  stop the run. The script does not repeat a `POST`. After a lost connection,
  the result is not known, and the message says so.
- A warning of the publish call is printed. It does not stop the submission
  (`blockOnWarnings` keeps its default, `false`).
- A `takenDown` item stops the run. A `warned` item gives a warning, because
  a new version can correct the violation ([S9]).
- A published version that is equal or newer stops the run. Each upload needs
  a larger version ([S10]).

## When a submission is in review (AC4)

Google documents that `cancelSubmission` cancels a pending review ([S3]), and
that the submission then goes back to draft. A publisher can cancel six times
in a day ([S11]). The pages do not say what `upload` or `publish` does during
a review. So the script never tries it.

| State of the submission | What the run does |
|---|---|
| none, `REJECTED`, `CANCELLED`, `PUBLISHED`, `PUBLISHED_TO_TESTERS` | Continues |
| `PENDING_REVIEW` | Stops and reports. No upload |
| `PENDING_REVIEW`, with `cancel_pending_review` | Cancels, waits until the state changes, then uploads |
| `PENDING_REVIEW` with the same version | Stops, also with `cancel_pending_review` |
| `STAGED` | Stops, also with `cancel_pending_review` |
| Any other state | Stops |

`STAGED` means that Google approved a version, and it waits for the owner. A
`publish` call on a staged item can publish that version with no review ([S6]).
The owner publishes it or discards it in the dashboard first.

A new submission starts a new review. The old place in the queue is lost.

## The publish type (AC6)

| Input `publish_type` | API value | Result |
|---|---|---|
| `after-approval` (default) | `DEFAULT_PUBLISH` | Google publishes the version after the approval |
| `staged` | `STAGED_PUBLISH` | The approved version waits for the owner |

Source: [S6]. The owner has 30 days to publish a staged version. Then it goes
back to draft ([S10]). The API cannot change the visibility. It uses the
visibility of the dashboard ([S1], [S5]).

## Sign-in (AC5)

1. The job asks GitHub for an OIDC token ([S12]).
2. `POST https://sts.googleapis.com/v1/token` exchanges it for a federated
   token with the scope `https://www.googleapis.com/auth/iam` ([S13]).
3. `POST https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/<email>:generateAccessToken`
   gives an access token of the service account ([S14]). Its only scope is
   `https://www.googleapis.com/auth/chromewebstore`, and it lives 30 minutes.

`chromewebstore` is the smallest scope that can upload and publish. The scope
`chromewebstore.readonly` can only read ([S5]). API v2 accepts a service
account ([S15]).

The other two methods keep a long-lived credential:

- An OAuth refresh token acts as the owner's Google account. It expires after
  7 days when the consent screen is external and in "Testing" ([S16]).
- A service account key is a private key. Google warns about it ([S15]).

**A difference from the text of AC5.** AC5 says that credentials come only
from GitHub secrets. This design has no stored credential. The three secrets
name the identity. The credential is the GitHub token of one job, and Google
accepts it only from the protected environment. The owner can refuse this
design. Then only the sign-in part of the script changes.

| Secret in the `chrome-web-store` environment | Value |
|---|---|
| `CHROME_WEB_STORE_PUBLISHER_ID` | The publisher ID from the dashboard |
| `CHROME_WEB_STORE_WIF_PROVIDER` | `projects/<number>/locations/global/workloadIdentityPools/<pool>/providers/<provider>` |
| `CHROME_WEB_STORE_SERVICE_ACCOUNT` | The email address of the service account |

The script never prints a token or one of these values. It writes no file.
The `id-token: write` permission is only on the `publish` job.

## Owner setup

An agent does none of these steps. Do step 1 first: GitHub makes a missing
environment without protection when a workflow names it.

1. **GitHub environment.** In Settings > Environments, make
   `chrome-web-store` ([S17]).
   - Required reviewers: the owner. Keep "Prevent self-review" off, because
     the owner also starts the run.
   - Deployment branches and tags: "Selected branches and tags", with only
     the branch `main`.
   - Clear "Allow administrators to bypass configured protection rules".
2. **Google Cloud project.** Make a project only for this use. Enable
   "Chrome Web Store API" ([S15]), "IAM Service Account Credentials API", and
   "Security Token Service API".
3. **Service account.** Make one, for example `atode-store-publish`. Give it
   no project role ([S15]). Make no key.
4. **Workload identity pool and provider** ([S18]):

   ```sh
   gcloud iam workload-identity-pools create github --location=global

   gcloud iam workload-identity-pools providers create-oidc atode-store \
     --location=global --workload-identity-pool=github \
     --issuer-uri="https://token.actions.githubusercontent.com/" \
     --attribute-mapping="google.subject=assertion.sub" \
     --attribute-condition="assertion.repository_id=='1486697025' && assertion.repository_owner_id=='192658957' && assertion.ref=='refs/heads/main' && assertion.environment=='chrome-web-store' && assertion.workflow_ref=='NakamaDevs/atode/.github/workflows/store-publish.yml@refs/heads/main'"
   ```

   Set no allowed audience. The default is the name of the provider, and the
   script asks for that audience.
5. **Let only this environment use the service account:**

   ```sh
   gcloud iam service-accounts add-iam-policy-binding <service account email> \
     --role=roles/iam.workloadIdentityUser \
     --member="principal://iam.googleapis.com/projects/<project number>/locations/global/workloadIdentityPools/github/subject/repo:NakamaDevs@192658957/atode@1486697025:environment:chrome-web-store"
   ```

   The subject has the IDs, because GitHub uses the immutable form for a
   repository that was made after 2026-07-15 ([S12]). The API of GitHub gave
   this prefix for this repository on 2026-12-22.
6. **Developer Dashboard.** In the Account section, add the email address of
   the service account ([S15]). A publisher can have only one. Copy the
   publisher ID from Publisher > Settings ([S5]).
7. **Secrets.** Put the three values in the `chrome-web-store` environment.
   Do not make them repository secrets.
8. **Item.** Fill the Store listing and Privacy tabs. When the visibility
   changes in the dashboard, publish by hand one time first. The API refuses
   to publish before that ([S5]).

## Known limits

- The service account can manage every item of the publisher. Google has no
  scope for one item.
- No test uses the real API. The first run can show a difference from the
  documentation.
- When the upload passes and the submission fails, the draft has the new
  package. A new run can then fail, because the version is not larger. Submit
  that draft in the dashboard.
- The run ends after the submission. It does not wait for the review. Google
  sends the result by email ([S9]).

## Criteria

```gherkin
Scenario: GH127-AC1 Publish a release only by hand on main
  Given a chrome-extension release tag
  When the owner starts the store-publish workflow on main
  Then the workflow checks that release and waits for the approval
  And a run on another branch stops with an error
```

```gherkin
Scenario: GH127-AC2 A failed check stops the run before a Store call
  Given a Store ZIP with a wrong sum, a key, another version, or other permissions
  When the publish command runs
  Then it prints each problem and exits with an error
  And it sends no HTTP request
```

```gherkin
Scenario: GH127-AC3 Upload the ZIP and submit it
  Given a Store ZIP that passes every check
  When the publish command runs
  Then it uploads the ZIP to the item and submits it for review
  And it reports the upload state and the review state
  And an error state makes the run fail
```

```gherkin
Scenario: GH127-AC4 Do not touch a submission in review
  Given an item with a submission in review
  When the publish command runs without cancel_pending_review
  Then it stops and sends no upload
  And with cancel_pending_review it cancels the submission before the upload
```

```gherkin
Scenario: GH127-AC5 Keep the sign-in small
  Given the publish job in the chrome-web-store environment
  When it signs in to Google
  Then the access token has only the chromewebstore scope
  And no token or secret is in the output
  And every action has a full commit SHA
```

```gherkin
Scenario: GH127-AC6 Choose the publish type
  Given the publish_type input
  When it is after-approval or staged
  Then the API gets DEFAULT_PUBLISH or STAGED_PUBLISH
```

```gherkin
Scenario: GH127-AC7 Test without the network
  Given the tests of the script with a stub for HTTP
  When the script tests and actionlint run
  Then they pass
  And docs/releasing.md has the section "Publish to the Chrome Web Store"
```

Proof: `scripts/test_store_publish.py` and `actionlint`. The owner's first
run is the proof with the real Store.

## Sources

- [S1]: API v1 to v2 migration
- [S2]: `fetchStatus`
- [S3]: `cancelSubmission`
- [S4]: `media.upload`
- [S5]: the guide of the API
- [S6]: `publish`
- [S7]: `UploadState`
- [S8]: `ItemState`
- [S9]: the review process
- [S10]: update an item
- [S11]: cancel a review
- [S12]: GitHub OIDC reference
- [S13]: Security Token Service `token`
- [S14]: `generateAccessToken`
- [S15]: service accounts for the Store API
- [S16]: OAuth 2.0 for Google APIs
- [S17]: GitHub environments
- [S18]: Workload Identity Federation for pipelines

[S1]: https://developer.chrome.com/docs/webstore/api/migration
[S2]: https://developer.chrome.com/docs/webstore/api/reference/rest/v2/publishers.items/fetchStatus
[S3]: https://developer.chrome.com/docs/webstore/api/reference/rest/v2/publishers.items/cancelSubmission
[S4]: https://developer.chrome.com/docs/webstore/api/reference/rest/v2/media/upload
[S5]: https://developer.chrome.com/docs/webstore/using-api
[S6]: https://developer.chrome.com/docs/webstore/api/reference/rest/v2/publishers.items/publish
[S7]: https://developer.chrome.com/docs/webstore/api/reference/rest/v2/UploadState
[S8]: https://developer.chrome.com/docs/webstore/api/reference/rest/v2/ItemState
[S9]: https://developer.chrome.com/docs/webstore/review-process
[S10]: https://developer.chrome.com/docs/webstore/update
[S11]: https://developer.chrome.com/docs/webstore/cancel-review
[S12]: https://docs.github.com/en/actions/reference/security/oidc
[S13]: https://docs.cloud.google.com/iam/docs/reference/sts/rest/v1/TopLevel/token
[S14]: https://docs.cloud.google.com/iam/docs/reference/credentials/rest/v1/projects.serviceAccounts/generateAccessToken
[S15]: https://developer.chrome.com/docs/webstore/service-accounts
[S16]: https://developers.google.com/identity/protocols/oauth2
[S17]: https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments
[S18]: https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines
