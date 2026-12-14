# Chyren iOS — Railway gateway reconnect + deploy path (BLK-3153.3)

Status: **blocked-on-RY** for the reconnect click itself. Everything below is
the exact path; nothing here guesses at dashboard state Devin cannot see.

## What expired

The Railway connector/token the crew uses to manage the production
mobile-gateway deployment. The gateway source is
`engine/Codebase/services/mobile-gateway` in `Mega-Therion/Chyren`.

## Ryan's clicks — reconnect

Pick whichever connector actually expired; both paths end the same way.

### If it is the Railway MCP/agent connector (most likely)

1. Go to **railway.com → Account Settings → Tokens** (or the workspace that
   owns the Chyren project → **Settings → Tokens**).
2. **Create Token**: name it e.g. `chyren-gateway-agent`, scope it to the
   project/workspace that hosts the mobile-gateway service, copy it once.
3. Re-enter it wherever the connector was configured:
   - Devin org: **Settings → Integrations/MCP** → Railway → reconnect/paste
     token.
   - Claude/other agent: the MCP server config for `railway` — replace the
     dead token, restart the client.
4. Verify: ask the agent to run the Railway status/list call — it should
   return the Chyren project and the gateway service without an auth error.

### If it is the GitHub↔Railway deploy connection instead

1. **railway.com → project → service → Settings → Source**: confirm the repo
   `Mega-Therion/Chyren` is still connected; if it shows disconnected, click
   **Connect Repo** and re-authorize GitHub (this is the click that actually
   needs Ryan's GitHub login).
2. Confirm the service's **Root Directory** still points at
   `engine/Codebase/services/mobile-gateway` (or the monorepo path the
   Dockerfile/build expects) and **Start Command** matches
   `npm start` / the built `server.ts` entry.

## Deploy path once reconnected

1. Merge order first: Chyren PR #400 → #399 (gateway fixes), then this
   session's safety endpoints when they land. Railway builds from `main`.
2. In Railway: **service → Deployments → ⋯ → Redeploy** (or push to `main`
   triggers it automatically if watch paths are set).
3. Smoke after deploy:
   - `curl -s https://<gateway>/health` → `{"status":"ok", ...}`
   - `curl -s https://<gateway>/me` without token → 401 (auth hook alive)
   - `curl -s -X POST https://<gateway>/v1/safety/reports` with a paired
     device token → 201 receipt (once safety routes ship)
4. Set `PRODUCTION_GATEWAY_URL` (GitHub variable on chyren-ios) to the
   Railway service's public `*.up.railway.app` HTTPS domain — only after the
   smoke passes.

## What Devin verified vs. what needs eyes

- Verified in repo: gateway is `services/mobile-gateway` (Fastify, device-token
  auth, port configurable); no `railway.json`/Dockerfile lives in the repo —
  the service config is entirely in the Railway dashboard, which is why the
  reconnect is a Ryan click.
- Not verifiable from here: which Railway workspace/project owns it, whether
  the expired connector is the MCP token or the GitHub source link. Ryan's
  first click disambiguates (step "If it is…" above).
