# Chyren Ship Plan — Round 7 convergence

**Status date:** 2026-12-13 (America/Chicago). Dates below are target estimates, not commitments or claims of completed work.

## Verified status ledger

| Workstream | State | Evidence / next gate |
|---|---|---|
| Chyren iOS PR #1 | IN DRAFT PR / EXACT-HEAD VALIDATION PENDING | [PR #1](https://github.com/Mega-Therion/chyren-ios/pull/1), branch safa/blk3131-avatar-first-ios. Live head advanced from the supplied snapshot. UI defects found in [run 49187738510](https://github.com/Mega-Therion/chyren-ios/actions/runs/49187738510) and reproduced at [run 49189526894](https://github.com/Mega-Therion/chyren-ios/actions/runs/49189526894): memory switch accessibility/interaction, ledger sheet dismissal, and post-chat privacy-screen synchronization. Fixes are committed (explicit switch style; return to parent ledger; navigation-aware UI assertions). Exact-head run 49191076096 was queued before the additional release-doc commits; it is not a final-head pass. Portable/integration/UI inventory remains 37 + 11 + 6 = 54; final branch SHA and CI receipt must be recorded from the post-documentation run. Draft/open/unmerged. |
| Gateway Chyren PR #399 | IN DRAFT PR | [PR #399](https://github.com/Mega-Therion/Chyren/pull/399), live head 53e0cd7334554b07e51f62b780fad770e18cd654 on safa/chyren-kokoro-explicit-voice-contract. Explicit Kokoro af_heart contract, validated output attestation and related speech tests/docs. Draft/open/unmerged; source tests are not deployment proof. |
| Gateway main route conflict repair PR #400 | OPEN / CI PENDING | [PR #400](https://github.com/Mega-Therion/Chyren/pull/400), head 347c84fc1c9954398e0287ed462efb32df17a852. Removes eight committed conflict-marker groups from engine/Codebase/apps/portal/src/app/api/mcp/route.ts while preserving the main/HEAD behavior; required checks are not yet green. Do not merge until all required checks pass. |

| Production deployment of gateway PR #399 | BLOCKED | No production deploy SHA, health receipt or production speech attestation is established in the checked PR record. Gateway operator must deploy after review and attach endpoint evidence. |
| Internal TestFlight | NOT STARTED / BLOCKED | The manual workflow is code-only until owner Apple and URL inputs exist. No archive, upload or TestFlight processing has been performed. |
| External TestFlight | NOT STARTED / BLOCKED | Depends on internal device QA, production gateway, server moderation/report/block and privacy/support operations. |
| App Store submission | NOT STARTED / BLOCKED | Depends on external-beta gates, owner/legal/product approvals, operational moderation and Apple's review. |

**SHIPPED (merged/deployed):** no Round 6 or Round 7 release item is classified as shipped in the evidence reviewed here. Code in a draft PR is not shipped software.

## Critical path and owner estimates

| Step | Owner | Depends on | Target date (estimate) | Exit evidence |
|---|---|---|---|---|
| Complete Round 6 tests, CI, release workflow and docs | Safa | Existing PR #1 branch | 2026-12-13 | Commit SHAs; XCTest result bundle; all required CI jobs green at exact SHA. |
| Independent review of iOS and gateway voice contract | Muse | Round 6 PR head; PR #399 exact head | 2026-12-14 to 2026-12-15 | Review findings closed or accepted explicitly; both PR heads and CI links recorded. |
| Supply Apple/team/app/key and live legal/support/gateway inputs | Owner-user | Apple Developer/App Store Connect access; gateway operator | 2026-12-14 to 2026-12-16 | GitHub Actions secrets/variables configured by owner; URLs return HTTPS; App Store Connect app and bundle ID match. |
| Merge/deploy gateway contract and verify speech | Owner-user / gateway operator (Devin if delegated) | Muse review of PR #399; gateway CI | 2026-12-15 to 2026-12-17 | Deployed commit SHA, /health and /speech/speak receipts attest Kokoro/model/af_heart; production retention and processor record supplied. |
| Owner-configured signed archive (BUILD_ONLY) | Safa + owner-user | Owner inputs; merged app PR; gateway readiness; CI green | 2026-12-17 to 2026-12-18 | Manual workflow run succeeds; signed archive and IPA artifact; unique build number; export validation; no upload. |
| Physical device QA and internal TestFlight | Owner-user + Safa; Apple processes | Signed IPA; two physical iPhones preferred; demo gateway | 2026-12-18 to 2026-12-21 | Device checklist and latency receipt (>=20 sessions); crash review; owner explicitly selects UPLOAD; App Store Connect shows processed internal build. |
| External TestFlight beta | Owner-user + Muse; Apple review | Internal QA; moderation/report/block service; privacy/support URLs | 2026-12-22 to 2026-12-29 | Apple beta review approval; >=100 sessions; latency/crash gates pass; incident/feedback route tested. Apple processing/review is outside team control. |
| App Store submission readiness | Owner-user + Safa/Muse; Apple | 7 stable external-beta days; legal/privacy/safety evidence; review materials | 2027-01-05 to 2027-01-12 | Release checklist complete; >=500 sessions or documented owner exception; signed submission and owner approval. Apple final review is an external dependency. |

## Top risks and mitigations

1. **Whole-MP4 Wav2Lip latency (source-side probes measured 16.3–111.1 seconds).** The current /speech/speak_video contract returns only after the whole MP4 and has no first-frame stream or server cancel. Keep the iOS first-video deadline at 2 seconds; fall back to Kokoro audio plus canonical still portrait. Instrument release-to-audio, first usable avatar frame and full MP4 render independently. Do not describe a still portrait or timed phoneme graph as live facial lip-sync. Streaming audio-first/video-chunk delivery plus server cancellation is a separate gateway change.
2. **Production gateway hosting/auth.** No owner-confirmed production HTTPS URL, hosting/SLO, device-token rotation/revocation, reviewer-safe environment or deployed PR #399 receipt is established. Owner/operator supplies deployment, health and pairing proof; credentials stay in GitHub Actions Secrets.
3. **Reports, blocks and moderation operations.** Current iOS report queue and conversation block are device-local. Before external beta, gateway must filter before response delivery, return stable message/actor IDs, accept authenticated idempotent reports with durable receipt IDs, support service-level blocks, publish policy/version and name an escalation owner/SLA. Test successful receipt, duplicate/idempotency, auth failures and 5xx behavior.
4. **Privacy/support URLs and processor truth.** The app currently reports the production privacy URL as unconfigured. Owner must publish policy/support pages and confirm gateway processors, regions, logs, backups, retention, deletion and privacy label; test links from the app.
5. **Apple account and signing.** No Apple Team, ASC app, API key or signing proof was supplied. Use automatic Xcode distribution signing via the App Store Connect API key; fail preflight when IDs/keys/URLs are absent or placeholders. Owner controls secret entry and any UPLOAD dispatch.
6. **Device-only behavior.** Simulator cannot establish real microphone quality, Bluetooth routes, Siri/call interruption, barge-in, audio/video sync, thermal/battery behavior or physical VoiceOver behavior. Run the physical-device checklist on at least two iPhones before external beta.
7. **Nine unused canonical portrait assets.** Keep their inventory marked catalog-only; only the runtime avatar image/video are used in the app flow. Owner verifies rights/consent and either retains the nine as documented catalog or removes them from release bundles. Do not introduce random avatar rotation.

## Go / no-go gates

| Gate | Internal TestFlight | External TestFlight | App Store submission |
|---|---|---|---|
| CI / tests | 100% passing; no skipped required suite; exact current head green | 100% passing on merged commit and release candidate | 100% passing; release tag CI green |
| Automated counts | 37 portable core + 6 UI + 11 mock HTTP integration tests (54 expected) | Same or higher; zero quarantined failures | Same or higher; no waived failures without owner sign-off |
| Time-to-first-audio (recording release to audible) | p50 <=10 s; p95 <=25 s over >=20 device turns | p50 <=8 s; p95 <=20 s over >=50 turns | p50 <=5 s; p95 <=12 s over >=100 turns |
| First usable avatar frame | Static canonical frame p50 <=1 s, p95 <=2 s | Same | Same |
| Whole-MP4 behavior | Fall back to audio/still portrait within 2 s when video is late | Same; animated MP4 p50 <=8 s / p95 <=20 s or ship explicitly as still-avatar audio mode | Same; no live lip-sync claim unless measured animated-frame gate passes |
| Stability | 0 crashes in >=20 scripted device sessions | >=99.5% crash-free over >=100 sessions; no unresolved critical-flow crash | >=99.8% crash-free over >=500 sessions, or explicit owner-approved low-volume exception |
| Safety/privacy | Staging endpoint tests; no user-facing safety guarantee | Server filter/report/block receipts and staffed escalation/SLA; URLs live; processors/retention confirmed | Guideline 1.2 controls operational; remote deletion/revocation policy tested; final privacy/legal approval |
| Device checks | Pairing, mic grant/deny, typed chat, interrupt, background, thermal and deletion smoke | Two supported iPhone/OS configurations, accessibility, >=20 voice sessions | Release candidate device matrix and rollback rehearsal |

A gate is NO-GO when evidence is absent, the required exact-head CI run is red/stale, a P0/P1 issue remains, secret scan finds an exposed credential, report/block controls are still local-only, or privacy/support/gateway inputs remain placeholders. An unmeasured metric is NOT VERIFIED, not a pass.

## Round 6 artifacts in this branch

- .github/workflows/ios.yml: immutable action pins, least-privilege permissions, concurrency, job timeouts, warnings-as-errors, Gitleaks secret scan, dependency review, simulator build/UI+integration tests and XCTest/coverage artifacts.
- .github/workflows/testflight.yml: workflow_dispatch only; BUILD_ONLY default; explicit UPLOAD gate; App Store Connect secret names only; fail-closed owner preflight; automatic signing; github.run_id build number.
- docs/RELEASE_CHECKLIST.md, docs/BRANCH_PROTECTION.md and this plan.

No TestFlight build/upload or App Store submission has been performed by this plan.


## Additional gateway repository-integrity finding (separate from the mobile gateway fix)

A scan of gateway main at `6d296ce9149e2532cb9b88c53c48e098a60660fd` found the MCP route conflict repaired in PR #400 plus **17 additional source-code files** with committed merge-marker blocks, and one synthesis Markdown document. The two parent trees of the merge commit (`c4670e33a250cdf66b98a436bee7d680a76299a8` and `72ad48e9e9eb94080e72fbdccbbb1f83324bd398`) contain clean versions of the affected files. The non-route source conflicts are not included in PR #400 because their alternatives differ in runtime behavior (for example, medulla-offline fallback, voice runtime API, terminal transcript flow, and UI rendering); they require a separately tested merge-resolution PR rather than a blanket side selection. Archived benchmark output also contains marker-like strings and is not treated as source code. This finding is separate from the route-only MCP/Vercel repair and should be tracked before declaring the whole Chyren repository conflict-clean.

**Gateway CI state at this update:** PR #400 required security, Rust/Python/Lean, gAIng, and claim-gate jobs are still queued (not failed, not passed). Its Vercel Preview Comments check passed; the production smoke job was skipped. PR #399's corresponding workflow matrix is also queued. Do not merge either gateway PR until required workflows actually execute and pass.

**iOS exact-head CI state at this update:** run [49191238752](https://github.com/Mega-Therion/chyren-ios/actions/runs/49191238752) for `512d341e4b3dc95f7b0410ac4d7500687bda62cc` has five successful checks (simulator build, portable core tests, dependency review, Stitch archive, secret scan); the UI + mock-gateway integration job is still running. It is not yet a 54-test green receipt.
