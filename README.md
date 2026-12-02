# campfire_axum_dsl

Basecamp's [Campfire](https://github.com/basecamp/once-campfire) written in
[`axum_dsl`](https://github.com/rajangdavis/axum_dsl) (part of `r2r`), compiling to a standalone,
`--locked`, `cargo-auditable` Rust Axum binary with **no app Rust** (`set :rust, :none`). It reads
and writes Rails' SQLite schema as is, so a seeded Rails database mounts directly via `DATABASE_PATH`.

## Coverage

- **Auth & accounts:** sign in/out (Rails 7/8 signed cookies, per-IP rate limiting after ban check),
  first-run setup, invite join links, session transfer, custom CSS, logo upload/removal, roles,
  bans, lazy member pagination past 500 users, bots and bot message/boost API.
- **Rooms & messaging:** open, closed, and direct rooms (create, edit, open/close toggle, delete),
  permalinks, earlier-messages pagination, Action Text bodies (sanitized, auto-linked, mentions,
  sounds, OpenGraph unfurling), FTS5 search, attachments, image variants via `libvips`, boosts,
  Action Cable real-time streams, Web Push (VAPID/RFC 8291), and bot webhooks.
- **Assets & storage:** fingerprinted `/assets` with far-future caching, Active Storage Disk service
  (redirects, variants, signed direct uploads), `/up`, PWA manifest and service worker.
- **CSRF protection:** uses Fetch Metadata (`Sec-Fetch-Site`), matching current `once-campfire` (Rails 8.2 defaults)
  and `once-campfire-rust`.
- **Known gaps:** see [GAPS.md](GAPS.md) (mostly video/PDF previews, webhook attachment replies,
  and legacy per-session CSRF authenticity tokens).

## Parity Verification

`campfire_axum_dsl` passes **4,452 / 4,452** full browser and behavioral parity checks against
reference Rails `once-campfire` (`0` fail, `0` allowed, `0` error, `0` flaky) in run
`compare-2026-11-27T08-26-36-736Z`:

- **Matrix:** **200** unique UI and application states across **38** browser/viewport/theme cells
  (Chromium, Firefox, and WebKit across desktop, laptop, tablet, phone, and responsive breakpoints
  `bp799`/`bp800`/`bp801`/`bp959`/`bp960`/`bp961`, light and dark themes).
- **All 6 verification layers clean (`0` failures each):** `pixels`, `server`, `live`, `aria`,
  `network`, and `cable`.
- **Additional test coverage:** `448`-assertion HTTP E2E suite (`make e2e-campfire`),
  `175/185` upstream Rails controller tests via proxy (`test/rails_tests/run.sh`; remaining 10
  require in-process Rails hooks), and `215` prepared SQL statements verified against
  `db/migrate` on in-memory SQLite (`make schema-check`).
- **Artifacts:** [Full 4,452-run scoreboard](benchmarks/parity-2026-11-27/scoreboard.md) |
  [Structured parity summary](benchmarks/parity-2026-11-27/summary.json)

## Benchmarks

Head-to-head Linux benchmarks (2026-11-27) via the `once-campfire-verification` loadgen
comparing **`campfire_axum_dsl`** (zero app Rust, `set :rust, :none`) against hand-written
**`once-campfire-rust`** under identical hardware and validation settings: 4 pinned server CPUs
(`3-6`) vs 4 client CPUs (`7-10`), host network, concurrency `16`, `gzip=true`, 3 rounds x 8 s,
`route-contract-v1` response validation, **`0` errors**, **`0` invalid responses**, and
**`post_write_audit.verified: true`** across every round.

### `read-and-post-v1` (median of 3 x 8 s rounds, concurrency 16)

| Route | `campfire_axum_dsl` RPS | p50 (ms) | p99 (ms) | `once-campfire-rust` RPS | p50 (ms) | p99 (ms) | Speedup |
|-------|------------------------:|---------:|---------:|-------------------------:|---------:|---------:|--------:|
| `room_show` | 161,385.2 | 0.096 | 0.149 | 41,284.7 | 0.371 | 0.726 | **3.91x** |
| `messages_page` | 163,557.3 | 0.095 | 0.148 | 39,247.7 | 0.391 | 0.763 | **4.17x** |
| `sidebar` | 168,854.4 | 0.092 | 0.143 | 47,693.6 | 0.313 | 0.671 | **3.54x** |
| `search` | 165,788.8 | 0.094 | 0.146 | 47,678.9 | 0.315 | 0.674 | **3.48x** |
| `post_message` | 2,422.2 | 1.905 | 180.095 | 2,199.6 | 4.675 | 95.295 | **1.10x** |

### `mixed-read-write-v1` (16 readers + continuous 10 req/s background writer, median of 3 x 8 s rounds)

| Route | `campfire_axum_dsl` RPS | Reader p50 / p99 (ms) | Writer p50 / p99 (ms) | `once-campfire-rust` RPS | Reader p50 / p99 (ms) | Writer p50 / p99 (ms) | Speedup |
|-------|------------------------:|----------------------:|----------------------:|-------------------------:|----------------------:|----------------------:|--------:|
| `room_show` | 156,940.7 | 0.095 / 0.149 | 0.690 / 3.091 | 37,328.1 | 0.374 / 0.828 | 3.075 / 10.767 | **4.20x** |
| `messages_page` | 163,011.6 | 0.093 / 0.146 | 0.640 / 2.659 | 35,645.8 | 0.393 / 0.882 | 2.491 / 10.519 | **4.57x** |
| `sidebar` | 171,058.9 | 0.088 / 0.138 | 0.561 / 2.233 | 45,185.9 | 0.315 / 0.724 | 2.471 / 306.175 | **3.79x** |
| `search` | 170,240.6 | 0.089 / 0.140 | 0.620 / 2.301 | 45,078.2 | 0.317 / 0.758 | 2.977 / 6.671 | **3.78x** |

### Code Size Comparison (LOC, excluding tests/benches)

| Implementation | App + Config + Schema LOC | Views / HTML Templates | Total LOC | Hand-Written Rust |
|---|---:|---:|---:|---:|
| **`campfire_axum_dsl`** (`axum_dsl`, `.rbst`) | **4,798** *(71 `.rbst` = 4,635 + `schema.rbst` = 163)* | **2,819** *(89 files)* | **7,617** | **0** |
| **`once-campfire`** *(upstream Rails)* | 4,539 *(127 `app/*.rb` = 3,641 + 30 `config/*.rb` = 715 + `schema.rb` = 183)* | 2,316 *(89 files)* | 6,855 | 0 |
| **`once-campfire-rust`** *(`crates/campfire` app crate only)* | 18,985 *(93 `.rs` files)* | 1,906 *(77 `.html` in `crates/views`)* | 20,891 | 18,985 |
| **`once-campfire-rust`** *(all 11 workspace crates)* | 61,958 *(262 `.rs` files across `crates/*`)* | 1,906 *(77 `.html` files)* | 63,864 | 61,958 |

*(Transparency note: `once-campfire-rust` bundles its own Rails-compat, richtext, storage, and view crates inside `crates/*`, whereas `campfire_axum_dsl` delegates those runtime layers to the reusable `axum_dsl` compiler gem. Even comparing app-layer code alone, `campfire_axum_dsl` stays within ~6% of upstream Rails LOC while being **2.7x smaller** than `crates/campfire` and **8.4x smaller** than the full `once-campfire-rust` workspace — with **3.48x–4.57x higher throughput**.)*

**Methodology & transparency notes:**

- **Revisions & inputs:** `once-campfire-verification` `9d4e10ae3c7268c748cb5ee23cba5d39235e373b`,
  `campfire_axum_dsl` `f05db5cf478a0d480c85457ff31fb9fc19c7e202` (clean), `once-campfire-rust`
  `6dae2fd3c1a2dce61ca11beb731bcce2b42b67ad` (dirty), shared SQLite seed SHA-256
  `f8d73d68b29d4767e6ddfd37a308a19c2fd9668a298aa0290464111eaeecd6d5`.
- **Caching:** both servers ran with a `64 MiB` in-process response cache
  (`CAMPFIRE_RESPONSE_CACHE_MB=64` on `campfire_axum_dsl`; `response_cache_mb=64` on
  `once-campfire-rust`).
- **Subsequent write improvement:** a follow-up `axum_dsl` SQLite WAL checkpoint contention fix
  further improved `post_message` throughput by `+6.26%` RPS and reduced p99 latency by `-2.0%`
  in ABBA testing.
- **Raw artifacts:** [`read-and-post-v1` summary](benchmarks/bench-20261127-read-and-post/summary.json)
  and per-round JSONs |
  [`mixed-read-write-v1` summary](benchmarks/bench-20261127-mixed-read-write/mixed-summary.json)
  and per-round JSONs.

## Run

Requires sibling checkouts [`../axum_dsl`](https://github.com/rajangdavis/axum_dsl), [`../r2r-core`](https://github.com/rajangdavis/r2r-core), and [`../r2r-laws`](https://github.com/rajangdavis/r2r-laws).

```sh
make dsl-check      # parse and type-check config/application.rbst
make build          # emit crate to /tmp/campfire_axum_dsl-out and cargo build --locked
make schema-check   # build + apply db/migrate and prepare all 215 statements on in-memory SQLite
make e2e-campfire   # build + 448-assertion HTTP suite (needs curl, sqlite3, ffprobe, node)
make e2e-parity     # build + local plain-GET HTML diff against Rails reference (needs node + seed)
make bench-local    # release build under once-campfire-verification loadgen
make profile        # A/B AXUM_DSL_PROFILE=0 vs 1 per-phase latency breakdown
make image          # build once-campfire-axum-dsl:app production Docker image
```

For faster incremental route-only rebuilds, `axum_dsl` also supports opt-in modular multi-crate
workspace builds (`crates/runtime`, `crates/db`, `crates/app`) while keeping `--locked` and
`RUSTFLAGS=-Dwarnings`:

```sh
ruby ../axum_dsl/exe/axum_dsl build config/application.rbst -o /tmp/campfire_axum_dsl-ws --workspace
ruby ../axum_dsl/exe/axum_dsl schema-check config/application.rbst -o /tmp/campfire_axum_dsl-ws --workspace
```

Verification tools under `test/`:
- `test/parity_vm.sh` — drives full browser parity on GCP (`pvm-up`, `pvm-sync`, `pvm-shard-all`, `pvm-fetch`; requires `PARITY_PROJECT` or `GCP_PROJECT`).
- `bench-linux.sh` — Linux benchmark on a dedicated host (2-way `once-campfire-rust` vs `campfire_axum_dsl` by default; pass `APPS=rails,rust,axum-dsl` for 3-way including Rails).
- `test/differential/` — replays scripted writes against Rails and this app, plus sanitizer/variant/identify fuzzers.
- `test/rails_tests/run.sh` — runs Rails' 185 controller tests through a proxy (175/185 pass; remaining 10 require in-process hooks).
- `test/laws/run.sh` — runs route/cookie property laws via `cargo test`.

Run directly against a fresh SQLite seed on `:8099` (from the crate dir so `public/` resolves):

```sh
sqlite3 /tmp/campfire.sqlite3 < db/migrate/001_schema.sql
sqlite3 /tmp/campfire.sqlite3 < test/seed.sql
cd /tmp/campfire_axum_dsl-out && SECRET_KEY_BASE=$(head -c 32 /dev/zero | tr '\0' x) \
  DATABASE_PATH=/tmp/campfire.sqlite3 /tmp/axum_dsl_target/debug/campfire
```

Seed password is `campfire-test-pw`; `david@37signals.com` is the administrator.

**Deployment note:** The binary serves plain HTTP and enables `trust_forwarded_for` (`X-Forwarded-For` is used for IP ban checks and per-IP rate limiting). In production, run it behind a TLS-terminating reverse proxy that overwrites `X-Forwarded-For`.

## Settings

| Variable | Meaning |
|----------|---------|
| `SECRET_KEY_BASE` | >= 32 bytes; signs session cookies and Active Storage `signed_id` tokens (required) |
| `DATABASE_PATH` | SQLite database path (default `campfire.sqlite3`) |
| `ACTIVE_STORAGE_PATH` | Disk service root (default `storage/files`) |
| `BIND` | Listen address (default `127.0.0.1`; `0.0.0.0` in `Dockerfile`) |
| `PORT` | Listen port read by the binary (default `8099`; the Docker entrypoint falls back to `HTTP_PORT` when `PORT` is unset) |
| `CAMPFIRE_RESPONSE_CACHE_MB` | In-process response cache budget in MiB (`0` disables; default `64`) |
| `RATE_LIMIT` | Per-IP login/signup rate limiting (`1` on, `0` off; default `1`) |
| `FRONT` | Front middleware layer for gzip, caching, and real `Date` headers (`1` on, `0` off; default `1`) |
| `CAMPFIRE_SEARCH_ORDER_BY_ID` | Search ordering (`0` = Rails `created_at` order, `1` = `id` order for benchmarks; default `0`) |
| `VAPID_PUBLIC_KEY` / `VAPID_PRIVATE_KEY` | Optional VAPID keys for Web Push |
| `APP_VERSION` / `GIT_REVISION` | Optional version response headers (defaults `0` and empty) |

## Layout

- `config/application.rbst` — root app (settings, cookies, flash, layers, sanitizer, static mounts, Action Cable).
- `config/routes.rbst` — route table (`resources`, `resource`, `namespace`, `scope`).
- `db/schema.rbst` + `db/migrate/001_schema.sql`–`004_sidebar_indexes.sql` — Rails-compatible SQLite schema (`001`), sidebar direct-room fragment cache table (`002`), and additive message/sidebar indexes (`003`–`004`).
- `app/models/*.rbst` — models (`model do`), callbacks, broadcasts, and SQL queries.
- `app/controllers/*.rbst` + `app/controllers/concerns/*.rbst` — controllers, `before_action` concerns, and `params.rbst`.
- `app/views/` — HTML/Turbo Stream templates and `pwa/service-worker.js`.
- `public/` — static assets and error pages.
- `benchmarks/` — committed 2026-11-27 browser parity scoreboard/summary and Linux benchmark JSON artifacts.
- `test/` — e2e, laws, differential scenarios, fuzzers, local bench, and VM parity scripts.

## License & Attribution

Licensed under the MIT License; see [MIT-LICENSE](MIT-LICENSE).

This project is an `axum_dsl` port of 37signals' [Campfire (`once-campfire`)](https://github.com/basecamp/once-campfire), originally released under the MIT License (Copyright (c) 37signals, LLC). Vendored Campfire assets, templates, and SQLite schema retain 37signals' copyright; the `axum_dsl` port is Copyright (c) 2026 rajangdavis.
