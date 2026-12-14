# Chyren iOS — public site (privacy + support)

BLK-3153.5. Two static pages, host-ready. They contain no scripts, no
external requests, and no tracking — safe to host anywhere static.

- `privacy/index.html` → the public privacy policy URL
- `support/index.html` → the monitored support page URL

## Owner inputs before hosting (blocked-on-RY approval)

Each page has exactly two `<!-- PUBLISHER_CONTACT -->` …
`<!-- /PUBLISHER_CONTACT -->` marked regions:

1. **Contact address** — replace `REPLACE_ME` in `support/index.html` with
   the real monitored email (e.g. a `support@` mailbox Ryan controls), and
   mirror the same pointer in `privacy/index.html`.
2. **Effective date** — confirm or update in `privacy/index.html`.

After the swap, both pages are final; do not re-edit content without
updating `docs/PRIVACY.md` first so the public policy stays truthful to the
client's actual data flows.

## Hosting options (pick one, all free)

- **GitHub Pages** on this repo: Settings → Pages → Deploy from branch →
  `main` / `/site`. URLs become
  `https://<owner>.github.io/chyren-ios/privacy/` etc.
- **Vercel/Netlify**: import the repo, set root to `site/` (or add a
  `vercel.json`/`netlify.toml` with `publish_directory = "site"`).
- Any static host: upload the `site/` directory contents as-is.

## After the URLs are live

Set the GitHub Actions **variables** on `Mega-Therion/chyren-ios`:

- `PRIVACY_POLICY_URL` = `https://…/privacy/`
- `SUPPORT_URL` = `https://…/support/`

The TestFlight workflow fails closed until both are real `https://` URLs.
