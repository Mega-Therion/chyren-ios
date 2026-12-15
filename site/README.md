# Chyren iOS — public site (privacy + support)

BLK-3153.5. Two static pages, host-ready. They contain no scripts, no
external requests, and no tracking — safe to host anywhere static.

- `privacy/index.html` → the public privacy policy URL
- `support/index.html` → the monitored support page URL

## Owner inputs before hosting (blocked-on-RY approval)

The support page has one `<!-- PUBLISHER_CONTACT -->` …
`<!-- /PUBLISHER_CONTACT -->` marked region. The privacy page deliberately
points to the support page instead of republishing the same address:

1. **Contact address** — owner-approved public monitored contact in
   `support/index.html`.
2. **Effective date** — confirm or update in `privacy/index.html`.

After the swap, both pages are final; do not re-edit content without
updating `docs/PRIVACY.md` first so the public policy stays truthful to the
client's actual data flows.

## Hosting options (pick one, all free)

- **GitHub Pages** on this repo through `.github/workflows/pages.yml`.
  Branch publishing cannot use `/site` (GitHub branch sources only allow
  `/` or `/docs`), so the workflow uploads `site/` as a Pages artifact.
  Settings → Pages → Source must be **GitHub Actions**. URLs become
  `https://<owner>.github.io/chyren-ios/privacy/` etc.
- **Vercel/Netlify**: import the repo, set root to `site/` (or add a
  `vercel.json`/`netlify.toml` with `publish_directory = "site"`).
- Any static host: upload the `site/` directory contents as-is.

## After the URLs are live

Set the GitHub Actions **variables** on `Mega-Therion/chyren-ios`:

- `PRIVACY_POLICY_URL` = `https://…/privacy/`
- `SUPPORT_URL` = `https://…/support/`

The TestFlight workflow fails closed until both are real `https://` URLs.
