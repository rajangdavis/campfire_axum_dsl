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
- **Known gaps:** see [GAPS.md](GAPS.md) (mostly video/PDF previews, webhook attachment replies,
  and CSRF tokens beyond Fetch Metadata).

## Run

Requires sibling checkouts `../axum_dsl`, `../r2r-core`, and `../r2r-laws`.

```sh
make dsl-check      # parse and type-check config/application.rbst
make build          # emit crate to /tmp/campfire_axum_dsl-out and cargo build --locked
make e2e-campfire   # build + 448-assertion HTTP suite (needs curl, sqlite3, ffprobe)
make e2e-parity     # build + local plain-GET HTML diff against Rails reference (needs node + seed)
make bench-local    # release build under once-campfire-verification loadgen
make profile        # A/B AXUM_DSL_PROFILE=0 vs 1 per-phase latency breakdown
make image          # build once-campfire-axum-dsl:app production Docker image
```

Verification tools under `test/`:
- `test/parity_vm.sh` — drives full browser parity on GCP (`pvm-up`, `pvm-sync`, `pvm-shard-all`, `pvm-fetch`).
- `bench-linux.sh` — 3-way Rails vs `once-campfire-rust` vs `campfire_axum_dsl` Linux benchmark (see `../CAMPFIRE-C6-PLAN.md`).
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

## Settings

| Variable | Meaning |
|----------|---------|
| `SECRET_KEY_BASE` | >= 32 bytes; signs session cookies and Active Storage `signed_id` tokens |
| `DATABASE_PATH` | SQLite database path (default `campfire.sqlite3`) |
| `ACTIVE_STORAGE_PATH` | Disk service root (default `storage/files`) |
| `PORT` / `HTTP_PORT` | Listen port (default `8099`) |
| `VAPID_PUBLIC_KEY` / `VAPID_PRIVATE_KEY` | Optional VAPID keys for Web Push |

## Layout

- `config/application.rbst` — root app (settings, cookies, flash, layers, sanitizer, static mounts, Action Cable).
- `config/routes.rbst` — route table (`resources`, `resource`, `namespace`, `scope`).
- `db/schema.rbst` + `db/migrate/001_schema.sql` — tables and Rails-compatible SQLite schema.
- `app/models/*.rbst` — models (`model do`), callbacks, broadcasts, and SQL queries.
- `app/controllers/*.rbst` + `app/controllers/concerns/*.rbst` — controllers, `before_action` concerns, and `params.rbst`.
- `app/views/` — HTML/Turbo Stream templates and `pwa/service-worker.js`.
- `public/` — static assets and error pages.
- `test/` — e2e, laws, differential scenarios, fuzzers, local bench, and VM parity scripts.
