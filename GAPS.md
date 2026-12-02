# Remaining Parity Gaps

Everything from the initial porting log (21 tracks: cookies, redirects, rate limiting, Action Text sanitization,
libvips image variants, upload identification, Action Cable, Web Push, bot webhooks, direct uploads, Turbo frames,
format extensions) is closed. Six narrow differences from `once-campfire` remain:

1. **CSRF authenticity tokens:** write protection uses `use_layer :fetch_metadata` (`Sec-Fetch-Site`), matching current `once-campfire` (Rails 8.2 defaults) and `once-campfire-rust`; `csrf_meta_tags` emits an empty token and forms do not carry a legacy per-session authenticity token.
2. **Presence disconnect & mention involvement:** `PresenceChannel` runs `on_subscribe: :connect_membership`, but `on_unsubscribe` (disconnect) and mention-driven membership involvement updates are not wired.
3. **Bot webhook attachment replies:** text/plain and text/html webhook replies are posted back to the room; non-text binary attachment replies are not reproduced.
4. **Video & PDF previews:** image `:thumb` / `:square` / logo variants match Rails via `libvips`, but video/PDF thumbnail previews (requiring `ffmpeg` / `poppler`) are not reproduced.
5. **Conditional GET 304 on unbuilt logo/avatar variant:** when a variant has not been processed yet, a conditional GET generates it before answering 304 (Rails' `stale?` answers 304 without processing).
6. **Session transfer `return_to` cookie:** redeeming a transfer link redirects to `/` rather than `return_to_after_authenticating`.
