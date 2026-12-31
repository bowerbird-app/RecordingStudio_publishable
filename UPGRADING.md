# Upgrading

## 1.19.0 — Recording Studio gem pins

Install `recording_studio_publishable` 1.19.0. No migration.

The gemspec now requires `recording_studio_cache` `~> 0.11`. Development and dummy Gemfiles pin tag `v0.11.0`. Cache `0.11.0` keeps the `0.10.0` purge batch contract.

Development and dummy pins move to Recording Studio `~> 7.17` (`v7.17.0`), Flatpack `~> 0.5` (`v0.5.42`), Accessible `~> 0.71` (`v0.71.0`), API `~> 1.34` (`v1.34.0`), Attachable `~> 0.49` (`v0.49.2`), Cache `~> 0.11` (`v0.11.0`), Icons `~> 0.6` (`v0.6.0`), Logs `~> 0.10` (`v0.10.0`), Metrics `~> 0.12` (`v0.12.0`), Moveable `~> 6.2` (`v6.2.0`), Root Switchable `~> 0.23` (`v0.23.0`), Internationalization `~> 0.4` (`v0.4.0`), and Trashable `~> 1.4` (`v1.4.0`). The dummy also pins Admin `~> 2.35` (`v2.35.0`) and Orderable `~> 0.13` (`v0.13.0`). `view_component` stays `~> 4.19`.

Hosts on API `1.26` or newer set `config.root_type` on the public API (the dummy uses `"Workspace"`) and drop `api_management_authorization_required`. Hosts that load Admin `2.34` or newer pin Orderable.

Compare [v1.18.1...v1.19.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.18.1...v1.19.0).

## 1.18.1 — Public cacheable pages stay on the default locale

Install `recording_studio_publishable` 1.18.1. No migration.

A live published GET or HEAD that `HttpCache` marks public and cacheable now renders in `I18n.default_locale`. Accept-Language, the `recording_studio_locale` cookie, and a signed-in profile locale do not change that shared HTML, including the title, meta tags, layout, and `html` lang. Saved HTML is stored only when this request's cache decision is public, and it is built on the same render path, so a newly stored copy is also the default locale. A private policy, preview, draft, unpublished, grant-gated, missing, or shell-bypass response still renders in the visitor's locale.

The public ETag digest now includes `I18n.default_locale`, so a browser or CDN that still holds a pre-1.18.1 ETag does not get 304 for the old translated body. The saved-HTML cache key also includes `I18n.default_locale`, so a copy saved before 1.18.1 is missed and stored again on the next public visit. `rebuild_saved_html!` and `SavedHtml.delete_for` still find the current entry, and delete also drops a leftover key from before this change. A leftover with `expires_in` still expires on that timer.

After upgrading, purge the public edge cache for published pages, including pages that do not use saved HTML. An edge copy can stay translated until `s-maxage` ends. Press centers can keep that copy for up to a year.

A host that picks the language from the URL, such as `/de/...`, gets the default language on public cacheable pages. There is no opt-out.

Compare [v1.18.0...v1.18.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.18.0...v1.18.1).

## 1.18.0 — Cache 0.10 purge batch contract

Install `recording_studio_publishable` 1.18.0. No migration.

This release is breaking for hosts. Upgrade `recording_studio_cache` to `~> 0.10` first. Development and dummy Gemfiles pin tag `v0.10.0`.

A host purge adapter must be batch-aware and implement `call(batch)`. `batch` is `{ tags:, purges: }`. Each purge entry keeps `recording_id`, `public_path`, `tags`, `reason`, and `event`. An adapter that still reads `payload[:recording_id]` or `payload[:public_path]` receives a Hash batch and those top-level keys are missing. Update the adapter before relying on purge. Subscribers of `purge_edge.recording_studio_cache` also get one payload per batch.

A purge for one recording sends that recording tag and any explicit tags. It does not send the root tag. The root tag stays on `Cache-Tag` headers. Call `recording.purge_publishable_edge_cache!(scope: :root)` or `RecordingStudioPublishable.purge_edge_cache!(..., scope: :root)` when the whole workspace must leave the CDN. Publishable forwards `scope: :root` to `RecordingStudioCache::EdgeCache.purge`.

Publishable keeps calling `purge`. Hosts that want one adapter call per request or job enable cache `BatchMiddleware` and `BatchJob` themselves. `WindowTransitionJob` and `SavedHtmlRebuildJob` inherit `ActiveJob::Base`, so hosts batch them only via `ActiveSupport.on_load(:active_job) { include RecordingStudioCache::EdgeCache::BatchJob }`, not an `ApplicationJob` include. Featured In turns that batching on.

```ruby
# 1.17 adapter
def call(payload)
  CloudflarePurgeJob.perform_later(payload)
end

# 1.18 adapter
def call(batch)
  CloudflarePurgeJob.perform_later(tags: batch.fetch(:tags), purges: batch.fetch(:purges))
end
```

Compare [v1.17.2...v1.18.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.17.2...v1.18.0).

## 1.17.2 — Anonymous shell stays on the default locale

Install `recording_studio_publishable` 1.17.2. No migration.

When `edge_cache_signed_in_shell` is on, a cacheable public GET or HEAD renders the anonymous HTML shell in `I18n.default_locale`. The request's Accept-Language, country, and a signed-in profile locale do not change that document, so a CDN can store one shell. `?_origin=1` and the `recording_studio_locale` cookie still skip the shell and render in the viewer's locale.

`GET /publishable_viewer/:uuid` compares the signed-in profile locale with that default shell locale. A non-default profile locale, with no `recording_studio_locale` cookie, returns `reload_origin: true`. The hydration controller then reloads with `_origin=1`. A profile locale that already matches the default does not reload from locale alone.

Hosts that use `publishable_saved_html` with `edge_cache_signed_in_shell` on should run `rebuild_saved_html!` after upgrading. The saved-HTML cache key has no locale or publishable version, so a non-default-locale shell saved before 1.17.2 can keep being served until that rebuild.

Compare [v1.17.1...v1.17.2](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.17.1...v1.17.2).

## 1.17.1 — Hard delete purges the public edge-cache path

Install `recording_studio_publishable` 1.17.1. No migration.

Hard-deleting a published recording now purges its public URL. Publishable rows stay immutable, so `publishable.destroy` still raises. Destroy the publishable child recording first (`dependent: :restrict_with_error` blocks parent destroy while children remain). Before that child recording is destroyed, Publishable rebuilds the current slug path with `EdgeCachePaths` and calls `RecordingStudioCache::EdgeCache.purge`. The cache gem dispatches after commit and drops the payload on rollback.

Draft and unpublished publishables are not public cache entries. Hard-deleting those recordings purges nothing. Unpublish already purged the live path.

Trashable purge uses the same `recording.destroy!` path, so a published recording that is trashed and later purged also drops the public URL. If the parent or public path cannot be resolved, the gem logs a warning and still lets the hard delete finish. `delete_all` on recordings or publishable rows skips callbacks and does not purge. Call `recording.purge_publishable_edge_cache!` before a SQL delete.

Compare [v1.17.0...v1.17.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.17.0...v1.17.1).

## 1.17.0 — Opt-in anonymous shell and private viewer hydration

Install `recording_studio_publishable` 1.17.0. No migration.

Leave `edge_cache_signed_in_shell` false and published pages stay on the 1.16.2 cache rules. A signed-in viewer still follows `publishable_http_cache`. Preview, a private policy, and a missing page stay `private, no-store`.

Turn the flag on when a CDN should store one anonymous HTML shell for every visitor:

```ruby
RecordingStudioPublishable.configure do |config|
  config.edge_cache_signed_in_shell = true
  config.viewer_hint_cookie_name = "rs_signed_in" # or "fi_logged_in"
end
```

A public GET or HEAD then renders as a signed-out visitor, even when the browser sends session or remember cookies. A cacheable page writes public `Cache-Control` and `Cache-Tag`, strips `Set-Cookie`, and omits CSRF meta tags. Layouts can call `publishable_anonymous_shell?` or `publishable_edge_cache_shell?`. Host `request_actor` and `request_root` hooks must return `nil` when `RecordingStudioPublishable::AnonymousShell.active?(request)` is true. Do not fall back to `request.env["warden"]` on that shell. The same flag is on `request.env["recording_studio_publishable.anonymous_shell"]`.

These requests still skip the shell and stay `Cache-Control: private, no-store`:

- `?_origin=1`
- a `recording_studio_locale` cookie
- a non-GET/HEAD request
- preview, draft, unpublished, grant-gated (`publishable_http_cache` returns nil), and 404 responses

Hydration uses `GET /publishable_viewer/:uuid`, which never starts with `/published/`. The response is always `private, no-store` with `Vary: Cookie`, including error responses. Call `register_viewer_fragment` and `register_viewer_reload_origin` from an initializer. Fragment names replace an earlier provider. Reload-origin checks replace by `name:` or by the block's source location, so a reload does not stack duplicates. Each fragment provider must authorize record-level access for the signed-in actor before it returns HTML. Register slot HTML and origin-reload checks on the gem, not by monkeypatching:

```ruby
RecordingStudioPublishable.register_viewer_fragment("account_nav") do |controller:, recording:, actor:|
  controller.render_to_string(partial: "shared/account_nav", locals: { actor: actor, recording: recording })
end

RecordingStudioPublishable.register_viewer_reload_origin do |controller:, recording:, actor:|
  recording.recordable.try(:hidden_during_embargo?) && actor.present?
end
```

Mark replaceable regions with `publishable_hydrate_slot("account_nav")`. Recording Studio's default layout already prints `publishable_hydrate_root` at the end of the body. A copied layout should call that helper. A host that overrides `app/views/recording_studio/_default_layout_body_end.html.erb`, including Featured In, must keep `<%= publishable_hydrate_root if respond_to?(:publishable_hydrate_root) %>`. The Stimulus controller is `publishable-hydrate`. It makes no request when the hint cookie is absent. The host sets that cookie on sign-in. Featured In can set `viewer_hint_cookie_name` to `fi_logged_in`.

If a signed-in viewer has a profile locale that the anonymous shell did not render, and the `recording_studio_locale` cookie is absent, `GET /publishable_viewer/:uuid` returns `reload_origin: true`. The hydration controller then reloads with `_origin=1`.

Compare [v1.16.2...v1.17.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.16.2...v1.17.0).

## 1.16.2 — Trash purge prefers the child trashed with the parent

Install `recording_studio_publishable` 1.16.2. No migration.

After trash, `purge_publishable_edge_cache!` still rebuilds `public_path` from a trashed publishable child. If the parent has more than one trashed publishable child, the helper now prefers the child whose `trashed_at` matches the parent. If none match, it uses the most recently trashed child. Payload keys stay `{ recording_id:, public_path:, tags:, reason:, event: }`.

Compare [v1.16.1...v1.16.2](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.16.1...v1.16.2).

## 1.16.1 — Purge payloads keep public paths

Install `recording_studio_publishable` 1.16.1. No migration.

Unpublish and trash used to hand the purge adapter `public_path: nil`, because `published_url` is empty once the page is offline. The helper now rebuilds the former public path with `RecordingStudioPublishable::Routing.path_for`. That lookup still finds the publishable child after Trashable trashes it with its parent.

A live slug change now purges both URLs. `RecordingStudioCache::EdgeCache.purge` 0.9.0 forwards one `public_path` string and does not pass extra keys through to the adapter. Publishable therefore calls purge twice. Each adapter payload is still:

```ruby
{ recording_id: "...", public_path: "/blogs/<uuid>/<slug>", tags: [...], reason: "revised", event: "revised.recording_studio_publishable" }
```

The first payload carries the former path from `previous_state.slug`. The second carries the new path. Lifecycle `previous_state` and `current_state` now include `slug`.

Hosts that purge by URL (`files:` mode) should read `public_path` on every payload. Tag-only adapters can ignore the extra call.

Compare [v1.16.0...v1.16.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.16.0...v1.16.1).

## 1.16.0 — Edge cache policy and purge helpers

Install `recording_studio_publishable` 1.16.0. No migration. The gem now depends on `recording_studio_cache` `~> 0.9`.

Public HTTP cache stays the same while `RecordingStudioCache.configuration.edge_cache.enabled` is false. A public `HttpCachePolicy` still sends the browser `Cache-Control`, `Vary`, and `ETag`. There is no `Cache-Tag`.

Turn edge cache on in RecordingStudioCache, and set a purge adapter, when a CDN should store the live anonymous page:

```ruby
RecordingStudioCache.configure do |config|
  config.edge_cache.enabled = true
  config.edge_cache.purge_adapter = MyCdnPurgeAdapter.new
end
```

`HttpCachePolicy` accepts `s_maxage:` and `cache_tags:`. Leave them nil to use the cache gem defaults (`s_maxage` 300) and the recording tags. A public live show then gets `Cache-Control` and `Cache-Tag` from `RecordingStudioCache::EdgeCache`. Preview, a missing page, a private policy, and a signed-in viewer whose hook returns nil stay `private, no-store` with no `Cache-Tag`.

Edge caching requires Recording Studio `>= 7.16.2`, or a host layout that calls `publishable_document_security_tags`. Core's default layout then omits per-request CSRF and CSP meta tags on a public cached response. A copied layout should call the same helper.

Purge a page through the publishable helper so the parent recording, public path, and extra tags stay consistent:

```ruby
recording.purge_publishable_edge_cache!(reason: "revise", event: "revised")
RecordingStudioPublishable.purge_edge_cache!(recording: recording, tags: ["presskit"])
```

Publishable's subscriber only listens to Publishable's own lifecycle events: `published`, `unpublished`, and `revised`. Those already call the helper, including when `WindowTransitionJob` makes a scheduled publish or unpublish take effect. From 1.16.1, unpublish payloads keep the former `public_path`, and a slug change purges the old path and the new path. Trashing or restoring a published parent, and revising parent body content, do not emit those events and do not auto-purge. Call `recording.purge_publishable_edge_cache!` after those changes. After trash, that helper still fills `public_path` from the trashed publishable child. A recordable can add tags with `publishable_edge_cache_tags`. Downstream gems should call the helper instead of formatting `Cache-Tag` themselves.

Compare [v1.15.1...v1.16.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.15.1...v1.16.0).

## 1.15.1 — HTML 404 for missing public pages

Install `recording_studio_publishable` 1.15.1. No migration.

A missing or unpublished public HTML URL used to return `head :not_found` with an empty body. It now renders `FlatPack::EmptyState` inside the same public layout as a live page. The status stays 404. `Cache-Control` stays `private, no-store`.

JSON, Turbo Stream, XML, plain text, and other non-HTML requests still get a bare 404. The 404 page does not print the unpublished title, slug, SEO fields, or recording id.

Hosts that treated an empty 404 body as "no page" should key off the status code. Override `recording_studio_publishable/published/not_found` if the host wants different 404 copy. Keep that view on FlatPack components.

Compare [v1.15.0...v1.15.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.15.0...v1.15.1).

## 1.15.0 — Publishable head tags on the default layout

Install `recording_studio_publishable` 1.15.0. No migration.

`publishable_head_tags` defaults to `layout_slots: false`. A layout that prints the return value in `<head>` stays on the 1.14.0 tag set. The helper still rejects `title:`, still uses `og:type` `"article"`, and still returns blank for an unpublished page.

On Recording Studio's default layout, pass `layout_slots: true` and put the return value in `:head`:

```erb
<% content_for :head do %>
  <%= publishable_head_tags(layout_slots: true) %>
<% end %>
```

That fills `:document_title`, `:seo_description`, `:og_title`, `:og_description`, `:og_type`, and `:og_url` when the view has not set them. The layout writes those tags. The helper returns canonical, robots, `og:image`, `og:image:width`, `og:image:height`, and Twitter tags. A slot the view already set stays as it is. With SEO disabled for the type, `:seo_description` stays empty and canonical is omitted.

On Preview, `layout_slots: true` still returns `<meta name="robots" content="noindex,nofollow">`. It fills `:document_title` when that slot is empty.

`publishable_head_tags` and `publishable_document_title` are included on Action View. A host view or a mounted engine can call them without including `RecordingStudioPublishable::ApplicationHelper`.

Compare [v1.14.0...v1.15.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.14.0...v1.15.0).

## 1.14.0 — SEO tags for static pages

Install `recording_studio_publishable` 1.14.0. No migration.

`publishable_head_tags` is unchanged. A live record still needs `@publishable` and `@publishable_recording`, still defaults `og:type` to `"article"`, and still rejects `title:`.

A host page or a mounted engine screen that is not a publishable record can call `seo_head_tags`. The engine includes that helper on Action View.

On Recording Studio's default layout, call it from the view and put the return value in `:head`:

```erb
<% content_for :head do %>
  <%= seo_head_tags(
        title: "Help",
        description: "Find an answer.",
        canonical_url: "/help"
      ) %>
<% end %>
```

That fills `:document_title`, `:seo_description`, `:og_title`, `:og_description`, `:og_type`, and `:og_url`. The layout writes those tags. The helper returns canonical, robots, image, Twitter, and optional JSON-LD. A relative URL becomes absolute with `request.base_url`. `og_type` defaults to `"website"`. `site_name` and the social image fall back to `config.site_name` and `config.default_social_image`.

A layout that is not the default layout should pass `layout_slots: false` or `standalone: true` and print the full tag set in `<head>`.

Compare [v1.13.0...v1.14.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.13.0...v1.14.0).

## 1.13.0 — Reload the page after a publish transition

Install `recording_studio_publishable` 1.13.0. No migration.

Inline publish and unpublish still update the publish control in place. A host page that also changes other content on publish can ask for a full reload:

```ruby
include RecordingStudio::Capabilities::Publishable.to(
  public_controller: "press_kits",
  public_action: :show,
  reload: true
)
```

One control can opt in or out without changing the type:

```erb
<%= render RecordingStudioPublishable::QuickActions::Component.new(recording: recording, reload: true) %>
<%= render RecordingStudioPublishable::QuickActions::ListComponent.new(recording: recording, name: "menu", reload: false) %>
```

The per-render value wins. Desktop rows, phone menu rows, and schedule modal saves all follow the same flag. A denied publish still toasts and leaves the page as it is. After a reload that made the page live, the after-publish toast or modal still runs. Leave `reload` off and 1.12.1 behaviour stays.

Compare [v1.12.1...v1.13.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.12.1...v1.13.0).

## 1.12.1 — Phone menu shares the dropdown screen modals

Install `recording_studio_publishable` 1.12.1. No migration.

A host button group with `collapse: :menu` still asks the publish control for `menu_row`. That phone row still shows the collapsed publish section. It no longer renders a second set of Schedule, SEO, and Social modals. The phone rows open the dropdown modals, whose ids end in `-dropdown-schedule`, `-dropdown-search`, and `-dropdown-social`.

Turbo still refreshes the phone list after publish or unpublish. That update now targets `.publishable-quick-actions-phone-list`. A standalone list still uses `.publishable-quick-actions-list` and its own `-list-` modal ids.

Compare [v1.12.0...v1.12.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.12.0...v1.12.1).

## 1.12.0 — Opt-in saved HTML for public pages

Install `recording_studio_publishable` 1.12.0. No migration.

A published show stays private unless the recordable opts in with `publishable_http_cache`. Saved HTML uses that same rule. Anonymous HTML can change per request through a session, CSRF token, CSP nonce, or device cookie.

Add RecordingStudioCache on the host if it is not already there. Publishable does not depend on it. Without that gem, the opt-in does nothing and the page renders as before. Do not store this HTML in Recording Studio Artifacts. An Artifacts URL would skip Publishable's visibility checks, including embargoed content.

```ruby
def publishable_http_cache(_request)
  RecordingStudioPublishable::HttpCachePolicy.new(public: true, max_age: 300, etag: "#{id}:#{updated_at.to_i}")
end

def publishable_saved_html
  RecordingStudioPublishable::SavedHtmlPolicy.new
end
```

`SavedHtmlPolicy.new` keeps the copy until something rebuilds or deletes it. Pass `expires_in: 1.hour` to expire it after that time.

The saved copy is served only for an anonymous HTML request of a live page. Owner previews, signed-in visitors, visitors with grants, and early access still render their own page. An unpublished page is not served from a saved copy. JSON, Turbo Stream, XML, and text requests still return 406 when that format has no template.

When the page body changes, call the trigger. It drops the old copy and rebuilds in the background so the new copy is ready before anyone visits:

```ruby
recording.rebuild_publishable_saved_html!
# or
RecordingStudioPublishable.rebuild_saved_html!(recording)
```

Publish, unpublish, a live SEO or slug edit, and a scheduled window already enqueue that rebuild. Parent content `revise` does not. Call the trigger from the recordable after that edit. An embargo lift also does not emit a Publishable event. Call the trigger from the recordable or the embargo integration when the embargo lifts. Publishable does not depend on Embargo.

Press Kits need their own follow-up to opt in and call the trigger.

Compare [v1.11.1...v1.12.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.11.1...v1.12.0).

## 1.11.1 — 406 for unknown public page formats

Install `recording_studio_publishable` 1.11.1. No migration.

A public published page or preview requested as JSON, Turbo Stream, XML, or plain text returns 406 Not Acceptable when that format has no template. HTML still renders. A missing type-specific HTML template still falls back to the gem page. A missing HTML fallback still raises.

Compare [v1.11.0...v1.11.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.11.0...v1.11.1).

## 1.11.0 — Default SEO and social tags

Install `recording_studio_publishable` 1.11.0. No migration.

You can fill title, description, image, and site name for a live page when the saved fields are blank. Set them per type on `Publishable.to`, and set a site name or image for every type on the configuration.

```ruby
include RecordingStudio::Capabilities::Publishable.to(
  public_controller: "articles",
  public_action: :show,
  defaults: {
    title: ->(recording) { "#{recording.recordable.title} | Notes" },
    description: ->(recording) { recording.recordable.excerpt },
    image: "/icon.png",
    site_name: "Notes"
  }
)

RecordingStudioPublishable.configure do |config|
  config.site_name = "Studio"
  config.default_social_image = "https://example.test/studio-card.png"
end
```

A value is a string or a callable. The callable receives the parent recording, the same argument `modal:` uses. `->(recording) { ... }` and `->(recording:) { ... }` both work. Return a string, or nil when that page has nothing to add.

Saved fields win. `seo_title`, `seo_description`, `social_title`, `social_description`, and an attached social image replace the default. Clear the field and the default is used again. Keyword arguments to `publishable_head_tags` still win over saved fields.

The per-type image wins over `default_social_image`. The per-type site name wins over `site_name`. A type that omits `defaults` keeps the previous fallbacks, and now also uses `seo_title` for `og:title` when `social_title` is blank.

The callable runs only while that recording is live. A draft, a future go-live, and an unpublished recording do not call it and do not emit the default text or image. A preview emits only `noindex,nofollow`.

`og:image` from a default URL does not add width or height. An attached social image stays 1200 by 630. With an image, the Twitter card is `summary_large_image`. With none, it is `summary`.

Compare [v1.10.0...v1.11.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.10.0...v1.11.0).

## 1.10.0 — After a page goes live

Install `recording_studio_publishable` 1.10.0. No migration.

Publishing, the publish gate, and the lifecycle events are the same. What is new is optional, per type, and runs only after a person's own request has committed a change from not live to live.

```ruby
include RecordingStudio::Capabilities::Publishable.to(
  public_controller: "pages",
  public_action: :show,
  toast: true,
  modal: :share
)
```

`toast: true` uses "Published." Pass a string for your own line. `false` or omitting `toast` shows no line.

`modal: :share` opens the existing share sheet and fills in the public URL. `modal:` can instead be a callable that receives the parent recording and returns a path on your app, such as `->(recording) { "/live/#{recording.id}" }`. That path loads in a Flatpack navigable modal. One of those, not both. Omitting `modal` opens nothing.

The two can be set together. The toast then waits until the modal closes, so it does not sit on top of the modal. A toast with no modal still shows immediately. A type that sets neither behaves as it did in 1.9.0.

It runs from the publish control's Turbo response, from a schedule modal save that publishes now (`config.screens_in_modal`), and on the success page after a full-page publish. The success page is the full-page case. A refresh does not show it again.

It does not run for a draft, an unpublish, a future go-live, an SEO or social edit, a republish of a page that is already live, or a publish the gate denies. The window job that makes a scheduled page live has no person sitting there, so it does not toast, open a modal, or call your callable.

The share sheet and your path are built only when the recording is live after the write. Your callable runs only then. Return a path that starts with a single `/`. Anything else is dropped, and the publish still succeeds.

JSON from the publish controller, and the API and MCP snapshot, include `just_published`. It is `true` when that response's write made the recording live, and `false` when it did not. A denied JSON publish from the controller is:

```json
{ "error": { "code": "paid_plan", "reason": "Publishing is part of the paid plan." }, "just_published": false }
```

API and MCP denials still use the Recording Studio API error envelope. They do not add `just_published`. The success snapshot always includes the boolean.

Compare [v1.9.0...v1.10.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.9.0...v1.10.0).

## 1.9.0 — Publish gate

Install `recording_studio_publishable` 1.9.0. No migration.

Recording Studio 7.8 or later is required. The gemspec floor is `>= 7.8`, `< 8.0`, because publish now calls `RecordingStudio::GateRun`.

Publish, schedule, and republish run the gate `publishable.publish` before they write. With no checks registered, those actions are allowed. Existing hosts do not change.

Register a check to refuse a new go-live. The example allows an actor that responds to `paid?` and sends everyone else to the plans page. `paid?` belongs to the host. This gem does not define a plan.

```ruby
RecordingStudio.register_gate("publishable.publish", "paid_plan") do |actor:, recording:, **|
  next true if actor.respond_to?(:paid?) && actor.paid?

  RecordingStudio::GateDecision.deny(
    code: :paid_plan,
    reason: "Publishing is part of the paid plan.",
    redirect_to: "/plans"
  )
end
```

The check receives `actor:`, `recording:` (the parent page or article, not the nested snapshot), `status:`, and `publish_at:`. On the page and the modal, `actor` is the signed-in person. On the API, `actor` is the access grant's actor. A client-credentials token passes the API client, and `actor.owner` is the user. Return `true` to allow, `false` to deny with "This can't go live yet.", or `GateDecision.deny` to set a reason, a code, and an optional `redirect_to`. A check that raises is denied.

The gate does not run for unpublish, unschedule, SEO, or social edits. A page that is already live stays live. A denial does not write a row and does not record a publish event.

HTML follows `redirect_to` when the check set one. Otherwise the screen renders again with the reason, or with "This can't go live yet." A modal save returns 422 and shows that text once, in the modal. It does not add a toast. Publish now on the page still does. JSON from the publish controller returns 403:

```json
{ "error": { "code": "paid_plan", "reason": "Publishing is part of the paid plan." } }
```

API and MCP use the Recording Studio API envelope. The status is 403, `error.code` is `forbidden`, and `error.message` is the reason. Unpublish is not part of this gate. Who can edit is still an Accessible grant. This gate does not replace `authorize_management?`.

Compare [v1.8.1...v1.9.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.8.1...v1.9.0).

## 1.8.1 — Visible publish failures

Install `recording_studio_publishable` 1.8.1. No migration.

An inline publish or unpublish that fails appends a Flatpack toast. A rescued save says "Couldn't publish. Please try again." The log still has the exception. The control no longer renders `.publishable-quick-actions-alert`, and the stream no longer updates that class. A host rule for that class can go.

`QuickActions::Component` implements `menu_row`. A button group with `collapse: :menu` uses that for the phone menu. The wide row is still the dropdown. Publish and unpublish in the phone menu are the same PATCH forms.

`Publishables::Update` writes a rescued exception to the Rails log and still returns a failure. The toast shows that failure's message.

The gem does not call `register_page_nav`.

Compare [v1.8.0...v1.8.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.8.0...v1.8.1).

## 1.8.0 — Publish screens in modals

Install `recording_studio_publishable` 1.8.0. No migration.

Install Flatpack 0.2.27 or later and reload its JavaScript. There is no CSS change and no `flat_pack:install` step.

`config.screens_in_modal` defaults to `false`. Schedule, SEO, and Social stay full pages, and the publish control still links to them.

Set `config.screens_in_modal = true` and those three rows open Flatpack navigable modals. The modals are rendered with the publish control, so the host layout does not change. A direct visit to the same URL is still the full page. A save inside the modal closes it, shows a toast, and updates the status and the publish control on the page. An invalid save stays in the modal with the error. The schedule screen still sets the browser time zone and the Never placeholder from `publishable_schedule_controller`, including when that screen loads inside the modal.

`config/importmap.rb` already preloads `controllers/publishable_schedule_controller` on the `application` entry. Another entry, such as `landing`, keeps the pin and does not modulepreload it.

Compare [v1.7.5...v1.8.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.5...v1.8.0).

## 1.7.5 — Draft preview without a publishable child

Install `recording_studio_publishable` 1.7.5. No migration.

Preview of a recording that already has a publishable child is unchanged. People who can view it, including a view-only person, still see the draft, scheduled, or live page. Signed-out visitors still get 404.

A recording with no publishable child renders that same preview page for an owner, an editor, or an admin. A view-only person gets 404. The preview request does not create a publishable child or any other row.

Compare [v1.7.4...v1.7.5](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.4...v1.7.5).

## 1.7.4 — Shared publishable reads

Install `recording_studio_publishable` 1.7.4. No migration.

A request that loads several publishable recordables, or their parent recordings, shares the newest-parent lookup, the publishable-child lookup, and `published?`. `currently_published?` uses the loaded publishable row when that row is loaded and the recording filters can be answered in memory. One recordable on its own still reads on each call. Publish, unpublish, and `reload` drop the shared notes. Nothing is stored in `Rails.cache`.

Compare [v1.7.3...v1.7.4](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.3...v1.7.4).

## 1.7.3 — Object 200 schema

Install `recording_studio_publishable` 1.7.3. No migration.

The 200 schema for `publish`, `unpublish`, and `update_publishable` is `{ type: "object", properties: PublishableSnapshot.schema_properties }`. Snapshot fields, descriptions, and `tag_suffix` overlays are unchanged. MCP catalogs that list those actions pick up the object type on the next API reload.

Compare [v1.7.2...v1.7.3](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.2...v1.7.3).

## 1.7.2 — OpenAPI tag suffix

Install `recording_studio_publishable` 1.7.2. No migration.

`RecordingStudioPublishable::Api.override_openapi` accepts optional `tag_suffix` alongside title and description. The stored overlay is merged onto `Api.openapi_for` for that type and action. Recording Studio API uses that field for the MCP docs group (`"<owner> <suffix>"`).

A call with no title, description, or tag_suffix still clears the overlay. Passing only `tag_suffix` stores it and keeps the generic title and description. Title- and description-only callers are unchanged.

Compare [v1.7.1...v1.7.2](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.1...v1.7.2).

## 1.7.1 — Toolbar alignment

Install `recording_studio_publishable` 1.7.1. No migration.

The publish dropdown is an inline flex row. A blank alert is not in the HTML. The label no longer wraps its text in a second span. In an outlined button group, the trigger's top and height match the sibling buttons.

A turbo update still looks for `.publishable-quick-actions-alert`. When the alert was blank, the dropdown controller adds that hook above the trigger after connect. An alert passed into the component is rendered there from the start.

Rebuild host Tailwind after the bump so `inline-flex`, `items-center`, `flex`, `absolute`, `bottom-full`, `left-0`, and `z-50` are generated.

Compare [v1.7.0...v1.7.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.0...v1.7.1).

## 1.7.0 — First published time

Install `recording_studio_publishable` 1.7.0. Run the new migration. It adds nullable `first_published_at` and an index to `recording_studio_publishable_publishables`. There is no backfill.

`first_published_at` is the first time a publishable was live. A save sets it when the row is published and the window is open. The value is `publish_at` when that time is present and already due, and the current time when `publish_at` is blank. Scheduling a future `publish_at` leaves it empty. `WindowTransitionJob` stores `publish_at` in that column when the page actually goes live. Unpublish, republish, reschedule, and edits do not change it.

`update_publishable` and the publish form do not accept `first_published_at`. `publishable_public_read` returns it as an ISO 8601 string, or empty when the recording has never been live. The publish, unpublish, and `update_publishable` JSON include the same value.

Hosts that schedule pages need a real Active Job adapter so the go-live job runs. An inline adapter skips the job while `publish_at` is still in the future and does not run it later. A later save while the page is live stores `first_published_at` from `publish_at` if the job did not.

Compare [v1.6.2...v1.7.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.6.2...v1.7.0).

## 1.6.2 — Cleaned slugs

Install `recording_studio_publishable` 1.6.2. No migration.

`Publishables::Update` saves the cleaned slug. `My Slug` is stored as `my-slug`. `Bad Slug!!` is stored as `bad-slug`. When cleaning leaves nothing, the slug is `recording-` plus the first 8 characters of the parent recording id. The web form and `update_publishable` both use this write. A slug is not rejected. Slugs already stored stay as they are until the next update.

Compare [v1.6.1...v1.6.2](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.6.1...v1.6.2).

## 1.6.0 — Publish transition warnings

Install `recording_studio_publishable` 1.6.0. No migration.

A type or host gem can attach warning strings to a successful publish transition. Set `RecordingStudioPublishable.configuration.warnings_for` to a callable with `recording:` and `action:`. Return an array of strings. Return `[]` when there is nothing to say.

`RecordingStudioPublishable.warnings_for(recording:, action:)` runs that callable. With nothing registered it returns `[]`.

When the array has strings, they appear as `warnings` on the `publish`, `unpublish`, and `update_publishable` snapshot, and in the publish UI JSON, notice, inline success, and success page. When the array is empty, those surfaces stay as they were in 1.5.0.

Compare [v1.5.0...v1.6.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.5.0...v1.6.0).

## 1.5.0 — Recording Studio 7.8 and Flatpack 0.2

Install `recording_studio_publishable` 1.5.0. No Publishable migration.

Development and dummy Gemfiles pin Recording Studio `~> 7.8` (`v7.8.0`), Flatpack `~> 0.2` (`v0.2.0`), API `~> 1.21` (`v1.21.2`), Accessible `~> 0.58` (`v0.58.0`), Attachable `~> 0.34` (`v0.34.0`), Cache `~> 0.8` (`v0.8.0`), Icons `~> 0.5` (`v0.5.0`), Logs `~> 0.9` (`v0.9.0`), Metrics `~> 0.10` (`v0.10.0`), Moveable `~> 6.1` (`v6.1.0`), Root Switchable `~> 0.17` (`v0.17.0`), and Trashable `~> 1.3` (`v1.3.0`). The dummy also pins Admin `~> 2.20` (`v2.20.0`). Internationalization stays `v0.3.1`. `view_component` stays `~> 4.19`. Gemspec floors are unchanged.

Hosts MUST run the Recording Studio 7.4, 7.5 and 7.7 migrations if they have not.

flat_pack 0.2.0 is supported; hosts moving to 0.2 must remove the manual `flat_pack/heroicons` importmap pin and any `flat-pack--icon` controller registration.

Compare [v1.4.0...v1.5.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.4.0...v1.5.0).

## 1.4.0 — Description from the recordable

Install `recording_studio_publishable` 1.4.0. No migration.

Define `publishable_description` on a recordable when a published page should have a description before the SEO or social fields are filled in. Return a string, or nil. Leave the method undefined and Publishable does not read a body field.

```ruby
class Article < ApplicationRecord
  def publishable_description
    excerpt
  end
end
```

Publishable removes `script` and `style` text, strips the remaining HTML tags, squishes whitespace, and truncates the string to 160 characters on a word boundary. A blank result is omitted. A raised error is treated as nil.

The meta description is emitted only when SEO is enabled for that type. The order is the `description:` argument, then `seo_description`, then `publishable_description`.

`og:description`, `twitter:description`, and the share preview use the `social_description:` argument, then `social_description`, then `seo_description`, then `publishable_description`. The share preview has no keyword argument, so it starts at `social_description`.

`og:description` and `twitter:description` now use `seo_description` when `social_description` is blank. They did not do that before. The share preview already did.

Preview, a draft, a scheduled page, and an unpublished page do not call the method.

## 1.3.2 — Dependency pins

Install `recording_studio_publishable` 1.3.2. No Publishable migration.

Development and dummy Gemfiles pin Recording Studio `v7.7.2`, Flatpack `v0.1.380`, API `v1.19.0`, Accessible `v0.55.0`, Attachable `v0.33.2`, Cache `v0.7.1`, Icons `v0.4.2`, Logs `v0.8.2`, Metrics `v0.9.2`, Moveable `v6.0.3`, Root Switchable `v0.16.1`, and Trashable `v1.2.3`. The dummy also pins Admin `v2.19.1` and Internationalization `v0.3.1`. Gemspec floors are unchanged.

Hosts MUST run the Recording Studio 7.4, 7.5 and 7.7 migrations.

Hosts that hide trashed rows through `kept` load `recording_studio_trashable/query` (or the Trashable engine). Recording Studio 7.7 does not apply that filter on its own.

Compare [v1.3.1...v1.3.2](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.3.1...v1.3.2).

## 1.3.1 — Controller modulepreload follows the application entry

Install `recording_studio_publishable` 1.3.1. No migration.

`config/importmap.rb` pins `publishable_share_controller` and `publishable_quick_actions_controller` with `preload: "application"`. The `application` entry still modulepreloads both controllers. Another entry, such as `landing`, keeps both pins in the import map and does not modulepreload them. importmap-rails 2.2.2, the version in the dummy lockfile, accepts that preload value. The gemspec does not gain an `importmap-rails` dependency.

## 1.3.0 — Public link on the publish snapshot

Install `recording_studio_publishable` 1.3.0. No migration.

`publish`, `unpublish`, and `update_publishable` add `public_path` and `public_url` to the 200 body. Both are empty unless the recording is live. `public_url` is an absolute URL when `Rails.application.routes.default_url_options` has a host, and empty when that host is missing.

```ruby
Rails.application.routes.default_url_options = { host: "press.example.com", protocol: "https" }
```

Mailer `default_url_options` is a separate setting. Show and list payloads can call `recording.publishable_public_read` for `status`, `slug`, `publish_at`, `unpublish_at`, `public_path`, and `public_url`.

## 1.2.1 — Publish MCP copy

Install `recording_studio_publishable` 1.2.1. No migration. `publish`, `unpublish`, and `update_publishable` OpenAPI summaries, descriptions, and `update_publishable` field wording changed. Action names and fields did not.

## 1.2.0 — Public HTTP cache

Install `recording_studio_publishable` 1.2.0. No migration.

The public show stays private until a recordable opts in. Define `publishable_http_cache(request)` and return `RecordingStudioPublishable::HttpCachePolicy`. Return nil, or leave the method off, and the response is `Cache-Control: private, no-store` with no strong ETag from this gem.

The gem loads the session and sets `Current.actor` from the signed-in user when that attribute is still blank, then calls the hook. The hook can read `Current.actor`. Return nil for a signed-in viewer who should not share the public copy.

```ruby
def publishable_http_cache(_request)
  RecordingStudioPublishable::HttpCachePolicy.new(
    public: true,
    max_age: 300,
    stale_while_revalidate: 60,
    etag: "#{id}:#{updated_at.to_i}"
  )
end
```

`vary` defaults to `Accept-Encoding`. The gem calls the method only after it has a live publishable. Draft, scheduled, unpublished, missing, and preview requests do not call it and send `Cache-Control: private, no-store`. Preview is never cached.

On a public policy the response is `Cache-Control: public, max-age=300, stale-while-revalidate=60` (the last directive is omitted when `stale_while_revalidate` is nil), `Vary`, and a strong `ETag`. The etag is a digest of the policy `etag` plus the publishable id, status, slug, `I18n.default_locale`, `publish_at`, `unpublish_at`, and `updated_at`. Unpublish, republish, and an edit that changes `updated_at` change the digest. Put the recordable's own version in `etag` when the page body changes without a publishable write. A matching `If-None-Match` returns 304 before the inner controller runs. The gem skips the session write and strips `Set-Cookie`.

The public layout has to stop emitting per-request tokens when the policy is public. Call `publishable_document_security_tags` instead of `csrf_meta_tags` and `csp_meta_tag`. It emits both tags on every other response. A public policy also drops a nonce-based `Content-Security-Policy` header and clears the nonce. A policy that does not use a nonce stays.

Host filters that set cookies are stripped on a public cached page. Skip those filters in the host's own setup when they also change the HTML. Stripping the cookie does not undo a render that already varied by visitor.

The share sheet id is `publishable-share-` plus the publishable recording id, or the parent recording id when that child is missing. It is stable across requests. Hosts that rewrote a random id can delete that rewrite.

## 1.1.0 — Recording Studio API 1.1

Install `recording_studio_publishable` 1.1.0. Bump `recording_studio_api` to `1.1.0` or newer, below 2. Bump `recording_studio` to `7.1.0` or newer, below 8. No Publishable migration.

Attachable `v0.30.0` still requires API `< 1.0`. A host that installs both needs an Attachable release that allows API `>= 1.1`, `< 2.0`. That release also requires Flatpack `>= 0.1.376`.

API 1.0 removed `RecordingStudioApi::Hooks` and `RecordingStudioApi::Services::BaseService`. Publishable does not call them. Register service hooks on `RecordingStudio.configuration.hooks`.

API 0.26 resolves a member action id through the grant's accessible recordings before the handler runs. A trashed, foreign, or wrong-type id returns 404. Publishable's handlers still use `context.recording` and write as `access_grant.actor`.

Registration rejects unknown keywords. Publishable passes `capability`, `version`, `version_notes`, `http_verb`, `scope`, `required_role`, `handler`, `serializer`, `input_contract`, `openapi`, `openapi_for`, and `api`. Those keywords are accepted. Publishable does not declare `trashed_semantics`.

Delete a copied API 0.5.6 `RecordingStudio::Access.roles` shim. API 1.1 does not read it.

A host that copied `app/views/recording_studio_publishable/publishables/social.html.erb` should pass `picker_url: recording_studio_attachable.recording_attachment_picker_path(publishable_recording)` into the attachment image picker modal. Attachable uses that local as the search endpoint.

## 1.0.0 — Core service hooks

Install `recording_studio_publishable` 1.0.0. No migration. There is no alias and no compatibility shim.

`RecordingStudioPublishable::Hooks`, `RecordingStudioPublishable::Services::BaseService`, and `RecordingStudioPublishable.configuration.hooks` are gone. `configuration.to_h` no longer includes `:hooks_registered`.

`Update`, `Transition`, `EnsureChild`, and `Resolve` inherit `RecordingStudio::Services::BaseService`. Register `before_service`, `after_service`, and `around_service` on `RecordingStudio.configuration.hooks`. Core runs those hooks for every service from every gem. Check the service class before you act.

`before_service` receives the service class and the service arguments. `after_service` receives the service class and the result. `around_service` receives the service instance and the block that runs the service. Call that block, unless you are returning a result yourself.

`RecordingStudioPublishable.subscribe` and the `published.recording_studio_publishable` notifications are unchanged.

The engine no longer runs `:before_initialize`, `:on_configuration`, or `:after_initialize`. Nothing in the org listened for those events.

### Terms and conditions

Move these registrations from `RecordingStudioPublishable.configuration.hooks` to `RecordingStudio.configuration.hooks`.

- `SoleLive` registers `after_service` and a latch on `:recording_studio_terms_sole_live`. Keep the `Update` check. Move `hooks.on` and `hooks.registered?` for that latch to Core.
- `OutlinePublish` registers `around_service` and a latch on `:recording_studio_terms_outline_publish`. The hook already limits itself to `Update`. Move the latch the same way. Keep calling the block for every other service.
- `Published` uses the latch `:recording_studio_terms_published` to decide `installed?`. Move that latch to Core. Leave `RecordingStudioPublishable.subscribe(:published)` where it is.

### Broadcasts

Move the `after_service` block in `subscribe_publishable_writes!` to Core. Ignore service classes other than Publishable's. `SentPublishableLock` registers `around_service` and already limits the refusal to `Update` and `Transition`. Move that registration to Core and keep calling the block for every other service.

## 0.19.0 — SQL scopes for published and indexable lists

Install `recording_studio_publishable` 0.19.0. No migration. No new column.

`Page.published`, `Page.indexable`, and the other publish scopes run in SQL. `Page.indexable.limit(12)` and `Page.indexable.count` do not load every row. `Recording.currently_published` is the same kind of scope for recordings. Chain it.

The publish window is still `Publishable.currently_published`. A record is inside the window when status is published, `publish_at` is blank or at or before the current time, and `unpublish_at` is blank or after the current time. `publish_at` equal to now counts. `unpublish_at` equal to now does not.

Recordable scopes use the newest kept parent recording and that parent's kept publishable child. Kept means every registered recording filter passes. Trashable's filter is the usual one. An older parent recording does not put the recordable on the list. `Recording.currently_published` looks at that recording's own kept child, and the recording must be kept.

`indexable` also drops a robots value that contains `noindex`, including `noindexable`, and a canonical URL that is not a path or an http or https URL with a host. `http://` is not indexable. A blank canonical stays in `indexable`. The scope does not ask whether the public URL resolves. Call `indexable?` or `indexable_url` on the rows you render.

These scopes do not grant access. Accessible still decides who can read a root.

Nothing new becomes public. These rows drop out of the lists they used to match:

- A recordable with a trashed parent drops out of `published` and the other publish scopes. `indexable` already required a kept parent.
- A recordable drops out of a scope when only an older parent matches. The newest kept parent has to match.
- `http://`, `https://`, and `http:///path` drop out of `indexable`.
- A robots value that merely contains `noindex` stays out of `indexable`, and `indexable_url` now returns nil for it.
- A trashed recording is not `currently_published?`. `indexable?` on a recording is true only when that recording is the newest kept parent of an indexable recordable.

State changes still go through the publish services.

## 0.18.1 — Recording Studio API 0.24

Install `recording_studio_publishable` 0.18.1. Recording Studio API must be `0.24.0` or newer, below 1. Flatpack must be `0.1.341` or newer. No migration.

API 0.24 also requires Accessible `>= 0.44.0`, `< 1.0`, Logs `>= 0.8.0`, `< 1.0`, Metrics `>= 0.9.0`, `< 1.0`, Moveable `>= 5.0`, `< 6.0`, and Trashable `>= 0.17.0`, `< 1.0`. Publishable does not depend on those gems. Hosts that install API need them. Development and the dummy pin API `v0.24.0`, Moveable `v5.0.0`, Trashable `v0.17.0`, Accessible `v0.44.0`, Logs `v0.8.0`, and Metrics `v0.9.0`, on Recording Studio `v7.0.0`. The dummy no longer defines `Recording.recording_studio_trashable_kept_sql`. API 0.24 and Admin 2.16 call `Recording.kept` and `RecordingStudio.kept_sql`.

## 0.18.0 — Recording Studio 7 and one publishable child per parent

Install `recording_studio_publishable` 0.18.0 and Recording Studio `7.0.0` or newer, below 8. `root_recording_for` only finds a root. It returns `nil` and does not write. Create a root with `RecordingStudio.create_root_recording!`.

`RecordingStudioPublishable::Publishable` declares `one_per_parent: true`. One publishable recording is allowed directly under a parent. A second create raises `RecordingStudio::SlotTaken`, including when the existing child is trashed. Trashing a publishable does not free the slot. Revise the existing child, or remove that recording, before creating another. `EnsureChild` returns the kept child when a concurrent create loses the slot. When the only child is trashed, `EnsureChild` fails with `SlotTaken` and does not insert a replacement.

Lookup stays on `root_recording_for` and handles `nil`. Seeds and setup that used to create a root by looking it up pass an actor:

```ruby
root = RecordingStudio.create_root_recording!(workspace, actor: Current.actor)
```

A second call returns the same root and does not append another event.

### Migration

Copy the engine migrations, drop the old index, then generate core's index. Run `db:migrate` on a direct database connection. PgBouncer transaction pooling cannot run the drop: `disable_ddl_transaction!` splits the work across statements, Rails holds a session advisory lock, and `SET lock_timeout` and `SET statement_timeout` have to stay on that session. Check `pg_stat_activity` for an idle transaction first. The drop sets both timeouts to `0` so it waits for that transaction.

```bash
bin/rails generate recording_studio_publishable:migrations
bin/rails generate recording_studio:single_child_index
bin/rails db:migrate
```

`DropPublishableChildPerParentIndex` drops `index_rs_publishable_child_per_parent` with `CONCURRENTLY` when that index is present, including when it is `INVALID`. It does not recreate it. Core's generator writes the replacement. For an app whose only single-child type is Publishable, that migration is:

```ruby
class AddRecordingStudioSingleChildIndex < ActiveRecord::Migration[8.1]
  def change
    add_index :recording_studio_recordings,
              %i[parent_recording_id recordable_type],
              unique: true,
              name: "index_recording_studio_recordings_on_single_child",
              where: "recordable_type IN ('RecordingStudioPublishable::Publishable')",
              if_not_exists: true
  end
end
```

Run the generator in the host app. The `IN` list is every child type that is single under every parent when the generator runs, not only Publishable. Do not keep `index_rs_publishable_child_per_parent` beside `index_recording_studio_recordings_on_single_child`.

The old index ignored trashed rows. Core's index counts them. Before migrating, find parents that already have more than one publishable recording, trashed or not:

```sql
SELECT parent_recording_id, count(*)
FROM recording_studio_recordings
WHERE recordable_type = 'RecordingStudioPublishable::Publishable'
GROUP BY parent_recording_id
HAVING count(*) > 1;
```

Leave one recording under each of those parents. The new index will not build while a duplicate remains.

## 0.17.0 — Social images use Attachable upload routes

Install `recording_studio_publishable` 0.17.0. No migration. Keep Active Storage installed so attachment bytes have a place to live. Publishable still does not depend on Attachable in the gemspec; the host that shows the social form already mounts Attachable.

The social image picker posts direct uploads to Attachable's recording direct-upload route. That route authorizes `:upload` and calls `DirectUpload.prepare!`. The preview image loads through `attachment_preview_file_path` with the `social_share` variant. The form does not call `rails_direct_uploads_path` or `rails_blob_path`.

A host that copied `app/views/recording_studio_publishable/publishables/social.html.erb` should make the same two swaps. A host that copied Attachable's upload page should use `recording_direct_uploads_path(recording)` the way Attachable's uploader does.

When nothing in the host still needs Rails' public blob routes, set:

```ruby
config.active_storage.draw_routes = false
```

## 0.16.0 — Kept recordings

Install `recording_studio_publishable` 0.16.0 and Recording Studio `6.14.0` or newer. No migration.

Publish queries call `RecordingStudio::Recording.kept` and `RecordingStudio.kept_sql`. `RecordingStudioPublishable::TrashedAt` is gone. Publishable does not check for a `trashed_at` column and does not write its own `trashed_at IS NULL` SQL.

Core registers no filters, so `kept` matches every recording until an addon registers one. Trashable `0.16.0` registers that filter. Publishable does not depend on Trashable, so the gemspec does not require it. Development and the dummy pin Trashable `v0.16.0` and Accessible `v0.42.0`.

The unique publishable-child index is unchanged. `PublishableChildIndex::V1` still adds `trashed_at IS NULL` to that index only when the column is already on `recording_studio_recordings`.

## 0.15.0 — Publishable OpenAPI overrides and transition no-ops

Install `recording_studio_publishable` 0.15.0 and Recording Studio API `~> 0.23`. No migration.

`publish` on a recording that is already live returns the existing child and does not restamp `publish_at` or clear `unpublish_at`. `unpublish` on a recording that is already draft and not scheduled does not write, does not bump `updated_at`, and does not create a publishable child. A scheduled recording still unpublished to draft with both times cleared. `update_publishable` is unchanged: an empty or identical payload still saves.

Hosts can override OpenAPI title and description for one type:

```ruby
RecordingStudioPublishable::Api.override_openapi(
  type: "PressKit",
  action: :publish,
  title: "Press Kit - Publish",
  description: "Publishes this press kit so visitors can see the live page."
)
```

`Api.openapi_for(action: :publish, type: "PressKit")` returns that type's document. Other types keep the generic Publishable strings. The 200 response stays `PublishableSnapshot`. Recording Studio API `~> 0.23` merges that overlay into OpenAPI and the MCP catalog.

## 0.14.0 — Public share button

Install `recording_studio_publishable` 0.14.0. No migration.

`publishable_share_button(recording)` is available in every view. It renders a Flatpack copy button only while `recording.currently_published?` is true, and only when an absolute public URL can be built. The copied value is that public page URL. It is not the current request URL, an embed URL, or a preview URL.

```erb
<%= publishable_share_button(recording) %>
<%= publishable_share_button(recording, icon_only: false, style: :primary, label: "Copy link") %>
<%= publishable_share_button(recording, mode: :modal) %>
```

`mode: :copy` is the default and copies the public URL directly. `mode: :modal` opens a sheet. The sheet preview uses social title, then SEO title, then the recordable title, and social description, then SEO description. Its links are the same absolute public URL. `destinations` narrows or reorders `copy`, `native`, `linkedin`, `x`, `facebook`, and `email`. Style, icon, and label overrides still apply to the trigger in both modes.

A host that copied presskits' private share button should delete that copy and call this helper. The presskits fallback to the current request URL is not part of this button.

App-wide defaults:

```ruby
RecordingStudioPublishable.configure do |config|
  config.share_button = { style: :primary, icon: "link", icon_only: false, mode: :modal }
end
```

Per-call arguments win over `config.share_button`. Built-in defaults are icon-only, secondary, md, icon `arrow-up-tray`, label `recording_studio.publishable.share.label` ("Share"). The success text after a copy is Flatpack's clipboard copy.

## 0.13.3 — API publish writes as the grant actor

Install `recording_studio_publishable` 0.13.3. No migration.

`publish`, `unpublish`, and `update_publishable` pass `context.access_grant.actor` into the same Update/Transition services the UI uses. Host `authorize_write` hooks that call Accessible on that actor see the grant subject, not the API client. A denied write still raises `InvalidActionInputError`, the same as other service failures. Invalid publishable fields still raise `InvalidActionInputError`. Recording Studio API rejects a `client_credentials` token whose grant has no actor before the handler runs.

## 0.13.1 — Flatpack title character counts

Install `recording_studio_publishable` 0.13.1. No migration.

Social title and SEO title use Flatpack `TextInput` with `character_count: true` and `max_characters:` (70 and 60). `maxlength` stays on the input. The gem no longer draws its own counter paragraph or runs the inline title-counter script. The social image picker script is unchanged.

Counter text comes from Flatpack (`%{count}/%{limit} characters`). Flatpack ships English. A host that needs another language adds `flat_pack.text.characters_with_limit`.

`form.character_count` is still in this gem's locale files. Nothing uses it.

A host that copied the old counter markup should delete it and pass the Flatpack kwargs instead.

## 0.13.0 — Flatpack 0.1.331 dropdown hooks

Install `recording_studio_publishable` 0.13.0. No migration.

Flatpack must be `0.1.331` or newer. Reload Flatpack CSS and JavaScript. Rebuild host Tailwind so `ms-auto` exists if the host did not already use it.

Quick actions no longer subclass Dropdown. The kit component takes `menu_class:`, `menu_attributes:`, and `with_trigger_label`. The live label is still replaced in place. Publish and unpublish forms keep a surrounding menu open with `data-flat-pack-dropdown-keep-open`.

A host dropdown that copied this gem's old subclass, or that overrode `menu_classes` / `menu_attributes` / `button_attributes`, should call the kit component instead:

```erb
<%= render FlatPack::Button::Dropdown::Component.new(text: "Menu", style: :secondary) do |dropdown| %>
  <% dropdown.menu_item(text: "Rename", icon: "pencil", type: "button") %>
  <% dropdown.menu_html(render(publishable_quick_actions_list_for(page_recording, name: "menu"))) %>
<% end %>
```

Do not put those action-row forms in `menu_form`. That panel is for a field plus submit, and it turns the menu into a dialog.

## 0.12.2 — Housekeeping

Install `recording_studio_publishable` 0.12.2. No migration.

This release drops tracked SimpleCov output, leftover gem-template docs, a nested dummy GitHub workflow, and two stale notes files. Publishable behavior is unchanged.

## 0.12.1 — dummy Flatpack, Root Switchable, and Admin pins

Install `recording_studio_publishable` 0.12.1. No migration.

Development and dummy pin Flatpack `v0.1.329`, Root Switchable `v0.11.0`, dummy Admin `v2.5.1`, Accessible `v0.21.0`, Cache `v0.5.1`, Metrics `v0.6.1`, and Trashable `v0.11.3`. The dummy no longer patches PageNav or Card. Gemspec floors stay as they were (`flat_pack` `>= 0.1.315`).

Hosts still on Root Switchable 0.9.0 or Admin 2.3.0 with Flatpack 0.1.319 or newer should upgrade those gems (Root Switchable 0.11.0, Admin 2.5.1). Do not shim `anchor_url` / `anchor_label` or Card `style:`. Root Switchable 0.10.0 still calls Dropdown `button_attributes`, which Flatpack 0.1.329 removed.

## 0.12.0 — Recording Studio 6.1 layout

Install `recording_studio_publishable` 0.12.0. No migration.

Recording Studio must be `6.1.0` or newer. Flatpack must be `0.1.315` or newer. ViewComponent must be `4.14` or newer and below `5`. Rebuild host Tailwind after the Flatpack bump.

Quick actions use Flatpack 0.1.319's trigger button. On Flatpack 0.1.315 they call `Dropdown#button_attributes` instead. Development pins Flatpack `v0.1.329`.

Current releases of Accessible, Attachable, Cache, Metrics, Root Switchable, Trashable, API, Admin, and Internationalization still require `recording_studio` below 5. Bundler will not install this gem beside those releases. This repository's Gemfiles load `test/support/widen_recording_studio_requirement.rb` before the gemspec so the requirement becomes `>= 6.1.0`. A host that needs one of those gems today has to widen the requirement the same way. That file is not part of the installed gem.

Root Switchable 0.9.0 and Admin 2.3.0 still pass PageNav `anchor_url` / `anchor_label` and Card `style:` that Flatpack 0.1.319 and newer reject. From 0.12.1 the dummy pins Root Switchable 0.11.0 and Admin 2.5.1 instead of patching those constructors.

`config.layout` now defaults to `nil`. A `nil` setting uses `RecordingStudio.configuration.layout`, then `recording_studio/default_layout`. `false` renders no layout. A callable is invoked as `call(controller:)`. A blank string, a positional callable, or any other value raises `ArgumentError`.

`recording_studio_publishable/application` is still available, and it is a bare document. It does not draw the page heading, back control, or page nav. Publish screens no longer draw those in the view body. Leave `config.layout` nil to keep them. Set that layout name only when the host renders the heading and nav itself.

Do not hard-code `layout "recording_studio/default_layout"` on a controller. Call `recording_studio_layout` instead. `rake recording_studio:check_layouts` reports those hard-coded calls.

Publish screens set the page title with `content_for :title` and `content_for :subtitle`. Back and close use `flat_pack_page_nav`. The default layout draws one heading. A host view that also renders `FlatPack::PageTitle` for that same heading will show two.

Public pages also set `content_for :document_title` to `publishable_document_title`. That is the SEO title when one is saved, otherwise the parent title. The dummy layout and the bare engine layout use it for `<title>`. Recording Studio's default layout does not. A host layout that replaces the default layout should read `:document_title` for the `<title>` element and `:title` for the visible heading.

`recording_studio_page_nav` is gone. `publishable_hides_page_nav_right?` is how a host layout skips its own right-hand controls on publish, preview, and public screens. The gem no longer fills `:page_nav_right` with a placeholder.

Per-type `public_layout` still wins for the public page and for preview. `nil` uses the same layout chain as the management screens. `false` renders no layout.

## 0.11.0 — collapsed publish rows

Install `recording_studio_publishable` 0.11.0. No migration.

Flatpack must be `0.1.302` or newer. Reload Flatpack CSS and JavaScript. This Flatpack release does not need a Tailwind rebuild.

`ListComponent` is one collapsed line inside a host dropdown. The line shows Draft, the scheduled date, or Published, with that state's icon. Open it for the same rows as before. The separate status line is gone. The dropdown button is unchanged.

Turbo still leaves the outer wrapper in place. The list update redraws the whole collapse, header included. The alert above it still updates on its own.

## 0.10.0 — publish control placements

Install `recording_studio_publishable` 0.10.0. No migration.

Rebuild host Tailwind. This release pins Flatpack `v0.1.296`, and the icon and menu utilities come from that build.

Flatpack 0.1.296 drops Card `style:` (use the default card, or `border:` / `background:` / `shadow:`) and PageNav constructor keywords such as `anchor_href` and `secondary_anchor_href`. PageNav back and close are `with_back` and `with_close`. The dummy layout does that. A host that copied the old constructor call needs the same change.

The publish control no longer replaces its outer node after publish or unpublish. Turbo updates the label and the rows in every quick-actions control for that recording on the page. A host that targeted `#publishable_quick_actions_<id>` with a Turbo Stream replace should stop. The id still marks each wrapper. The stream uses Turbo `targets` and the shared classes `publishable-quick-actions-for-<recording id>` plus `publishable-quick-actions-state`, `publishable-quick-actions-menu-items`, `publishable-quick-actions-alert`, or `publishable-quick-actions-list`. The submitting control's size, name, and state overrides are what the other controls pick up.

Publish and unpublish are PATCH forms. Schedule, Preview, View, SEO, and Social stay links.

This gem does not call `register_page_nav`. To keep the dropdown in the page nav bar, register it from the host layout:

```erb
<% register_page_nav component: publishable_quick_actions_for(page_recording, name: "page-nav", size: :sm), role: :secondary %>
```

Use `ListComponent` (`render_publishable_quick_actions_list`) inside a host dropdown. Pass `name:` when the same page shows more than one control. `name:` is a short slug such as `menu`.

## 0.9.1 — concurrent publishable indexes

Install `recording_studio_publishable` 0.9.1, copy the new migrations, and migrate on a direct database connection:

```bash
bin/rails generate recording_studio_publishable:migrations
bin/rails db:migrate
```

Run `db:migrate` against Postgres itself, or through a pooler in session mode. These migrations cannot run through PgBouncer transaction pooling. `disable_ddl_transaction!` splits each migration into several statements that have to stay on one session. Rails also takes a session-scoped advisory lock for the migrator, and the migration sets `lock_timeout` and `statement_timeout` on that session. Transaction pooling can hand the next statement to a different server connection, which drops the lock and the settings.

### Before you migrate

Concurrent statements set `lock_timeout` and `statement_timeout` to `0`, so they wait until older transactions finish. An `idle in transaction` session holds its snapshot until it commits or rolls back, and the deploy waits with it. Check the oldest open transaction before you migrate:

```sql
SELECT pid, usename, application_name, state, xact_start, query
FROM pg_stat_activity
WHERE xact_start IS NOT NULL
ORDER BY xact_start
LIMIT 1;
```

If `xact_start` is old, or `state` is `idle in transaction`, commit or cancel that session first. Then migrate.

This is safe while the app is serving traffic. The new migrations build or drop indexes with `CONCURRENTLY`, so they do not take a long lock on `recording_studio_recordings` or on the publishables table. Each concurrent statement, including a cleanup `DROP INDEX CONCURRENTLY`, reads `SHOW lock_timeout` and `SHOW statement_timeout`, sets both to `0`, then restores the previous values. A short timeout is not used around those statements. It would also cover the wait inside `CREATE INDEX CONCURRENTLY`, so an older transaction would cancel the build and leave an INVALID unique index.

The migrations generator stamps a 14-digit host version by adding seconds on the clock, starting at the later of the current UTC second and that version. Second 59 rolls into the next minute. A host version that is not a 14-digit clock time, such as `001`, an 8-digit date, minute 60, or a 15-digit stamp, is not parsed as a time and is not cut down to 14 digits. Those copies use integer versions starting at `max(current UTC stamp, highest host version + 1)`, then `+ 1` for each following file.

Copied migrations call `RecordingStudioPublishable::PublishableChildIndex::V1`. That module stays frozen. A later change to this index ships as a new version of the module and a new migration.

### Fresh installs

`20250101000001` still creates the publishables table and its own indexes in a transaction. It no longer creates `index_rs_publishable_child_per_parent`. That unique partial index is created by `AddUniquePublishableChildIndexConcurrently`:

```sql
SHOW lock_timeout;
SHOW statement_timeout;
SET lock_timeout = '0';
SET statement_timeout = '0';
CREATE UNIQUE INDEX CONCURRENTLY IF NOT EXISTS "index_rs_publishable_child_per_parent"
  ON "recording_studio_recordings" ("parent_recording_id")
  WHERE recordable_type = 'RecordingStudioPublishable::Publishable' AND trashed_at IS NULL;
SET statement_timeout = '<previous>';
SET lock_timeout = '<previous>';
```

The `WHERE` clause omits `trashed_at` when that column is not on `recording_studio_recordings`. An index that already has this name is reused when it is unique, the column is `parent_recording_id`, and the normalized predicate matches.

If that index was built before `trashed_at` existed, its predicate is only `recordable_type = 'RecordingStudioPublishable::Publishable'`. That predicate is stricter: it also covers trashed rows. The migration does not drop it first. It builds `index_rs_publishable_child_per_parent_new` concurrently with the current predicate, checks that the new index is valid, drops the old index concurrently, then renames `_new` to `index_rs_publishable_child_per_parent`. The table has a unique index the whole time. If `_new` comes out INVALID, the migration drops `_new` concurrently and stops. The old index stays.

`_new` is reused only when it is unique, the column is `parent_recording_id`, and the normalized predicate matches. A stray valid index with that name, including a non-unique one, stops the migration. Neither index is dropped or renamed.

If `index_rs_publishable_child_per_parent` is already the correct valid index and a valid `index_rs_publishable_child_per_parent_new` is still beside it, drop the leftover by hand:

```sql
DROP INDEX CONCURRENTLY index_rs_publishable_child_per_parent_new;
```

If the drop is cancelled, the old index can be left INVALID while a matching `_new` is still valid. The error includes the repair steps. Run `bin/rails db:migrate` again. The migration drops that invalid index and renames `_new`.

Any other drifted predicate stops the migration. The message includes the repair steps below.

`20260516000100` does not create `index_publishables_on_status_and_publish_times` when a valid plain btree index on `status`, `publish_at`, `unpublish_at` is already there (`index_rs_publishables_on_state_window` on a fresh install). The existing index has to be non-unique, with no `WHERE`, no opclass, no sort order, and no `INCLUDE`. Expression indexes are not treated as that index. Fresh installs keep the one state-window index.

If nothing equivalent exists, `20260516000100` still runs:

```sql
CREATE INDEX IF NOT EXISTS "index_publishables_on_status_and_publish_times"
  ON "recording_studio_publishable_publishables" ("status", "publish_at", "unpublish_at");
```

### Hosts that already ran the old migrations

Leave the already-migrated files in place. The generator only copies the new migrations. `db:migrate` then:

- Skips the unique index when `index_rs_publishable_child_per_parent` already exists, is valid, and matches the column and predicate above.
- Drops `index_publishables_on_status_and_publish_times` only when `index_rs_publishables_on_state_window` exists, is that same plain btree index, and is valid:

```sql
SHOW lock_timeout;
SHOW statement_timeout;
SET lock_timeout = '0';
SET statement_timeout = '0';
DROP INDEX CONCURRENTLY "index_publishables_on_status_and_publish_times";
SET statement_timeout = '<previous>';
SET lock_timeout = '<previous>';
```

`index_rs_publishables_on_state_window` is not dropped. If the duplicate is already gone, the migration does nothing.

Rolling this migration back raises `ActiveRecord::IrreversibleMigration`. Recreating the duplicate would put a second identical index on a live table.

### Invalid unique index

`CREATE INDEX CONCURRENTLY` can be cancelled while it waits for an older transaction. Postgres leaves `index_rs_publishable_child_per_parent` behind with `pg_index.indisvalid = false`, and `IF NOT EXISTS` would then skip a rebuild.

If this run created that invalid index, the migration drops it with `DROP INDEX CONCURRENTLY` and stops. Nothing invalid is left behind. Fix the cause (often rows that collide, or a session that was cancelled) and run `bin/rails db:migrate` again.

An INVALID unique index that was already there is not dropped. A unique index with the right name and a different predicate is not dropped either. The migration stops and prints repair steps:

```sql
SELECT parent_recording_id, count(*)
FROM "public"."recording_studio_recordings"
WHERE recordable_type = 'RecordingStudioPublishable::Publishable' AND trashed_at IS NULL
GROUP BY parent_recording_id
HAVING count(*) > 1;
```

That `WHERE` clause is the one the migration would build. It omits `trashed_at` when the column is not on the table. When the query returns no rows:

```sql
DROP INDEX CONCURRENTLY "public"."index_rs_publishable_child_per_parent";
```

Use the schema-qualified name from the message if the index is not in `public`. Then:

```bash
bin/rails db:migrate
```

The migration runs `CREATE UNIQUE INDEX CONCURRENTLY` as shown above.

### Copied migrations that have not run yet

The generator will not overwrite a migration you already copied. If `create_recording_studio_publishable_publishables` or `add_indexes_to_publishable` is in the host app and has not been migrated, replace those files with the current gem copies (keep the host timestamp) before `db:migrate`. Otherwise the old copies still build the unique index inside a transaction and still add the duplicate status index.
