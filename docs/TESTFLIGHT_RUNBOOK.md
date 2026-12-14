# Chyren iOS — TestFlight runbook (BLK-3153.4)

Everything here is prep. Nothing uploads until Ryan runs the workflow with
`release_action: UPLOAD` and the secrets below exist. The workflow
(`.github/workflows/testflight.yml`) fails closed: it refuses to archive while
any required secret/variable is missing or still a placeholder.

## 1. Secrets and variables to create

Repo: `Mega-Therion/chyren-ios` → **Settings → Secrets and variables → Actions**.

### Secrets (repository secrets)

| Name | What it is | Where Ryan gets it |
|------|-----------|--------------------|
| `APPLE_TEAM_ID` | 10-char Apple Developer Team ID (e.g. `ABCDE12345`) | Apple Developer → **Membership** → Team ID |
| `IOS_BUNDLE_IDENTIFIER` | Reverse-DNS bundle id, e.g. `com.megatherion.chyren` | Must match the App ID registered in the Developer portal (step 2) |
| `ASC_APP_ID` | Numeric App Store Connect app ID (≥6 digits) | App Store Connect → app → **App Information** → Apple ID |
| `APP_STORE_CONNECT_API_KEY_ID` | Key ID of the App Store Connect API key | App Store Connect → **Users and Access → Integrations → App Store Connect API** |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer UUID for that API key | Same page, top of the keys list |
| `APP_STORE_CONNECT_API_PRIVATE_KEY` | Full contents of the `.p8` file, including `BEGIN/END PRIVATE KEY` lines | Download once from the same page (Apple shows it only once) |

### Variables (repository variables, not secrets)

| Name | What it is |
|------|-----------|
| `PRIVACY_POLICY_URL` | `https://…/privacy` — the approved public privacy page (BLK-3153.5) |
| `SUPPORT_URL` | `https://…/support` — the monitored public support page |
| `PRODUCTION_GATEWAY_URL` | `https://…` — the production mobile-gateway base URL the app pairs to |

## 2. Exact clicks for Ryan (blocked-on-RY)

Apple side, in order:

1. **developer.apple.com → Account → Membership**: confirm the team is active;
   copy the **Team ID**.
2. **Certificates, Identifiers & Profiles → Identifiers → +**: register an
   **App ID** (type: App), bundle id = the `IOS_BUNDLE_IDENTIFIER` value
   (explicit, not wildcard). Enable no extra capabilities unless the app needs
   them — the client uses no push, no associated domains.
3. **App Store Connect → Apps → +**: create the app record — platform iOS,
   name "Chyren", bundle id from step 2, SKU anything (e.g. `chyren-ios`).
   Copy the numeric **Apple ID** → `ASC_APP_ID`.
4. **Users and Access → Integrations → App Store Connect API → +**: create a
   key with role **App Manager** (minimum for uploads; Admin not required).
   Download the `.p8` immediately — it cannot be re-downloaded. Copy **Key ID**
   and **Issuer ID**.
5. Back in GitHub: ** chyren-ios → Settings → Secrets and variables → Actions**
   → add the six secrets and three variables above. Paste the `.p8` *file
   contents* (whole file, newlines intact) into
   `APP_STORE_CONNECT_API_PRIVATE_KEY`.
6. Set the three variables only after the privacy/support pages are live and
   approved (BLK-3153.5), and `PRODUCTION_GATEWAY_URL` after the Railway
   gateway deploy (BLK-3153.3).

## 3. Running the workflow

1. GitHub → **Actions → Chyren iOS TestFlight (manual only) → Run workflow**.
2. Inputs: `marketing_version` (owner-approved, e.g. `1.0.0`) and
   `release_action`:
   - `BUILD_ONLY` — archive + export IPA, upload as a workflow artifact for
     inspection. **Use this first.**
   - `UPLOAD` — additionally `xcrun altool --upload-app` to App Store Connect
     → TestFlight. Requires steps 1–5 complete.
3. Build number is the GitHub run id automatically; do not reuse.

## 4. What still blocks submission (not TestFlight)

Per `docs/APP_STORE_READINESS.md`: gateway-side content filter, report
delivery, service-level block, remote ledger deletion, device-token
revocation, public privacy/support URLs, age-rating answers, export-compliance
review, screenshots, physical-device QA. TestFlight itself can proceed once
signing secrets exist; App Store submission cannot.
