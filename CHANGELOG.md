# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.19.0] - 2026-12-31

### Changed
- The gemspec requires `recording_studio_cache` `~> 0.11`. Development and dummy Gemfiles pin tag `v0.11.0`. Cache `0.11.0` keeps the `0.10.0` purge batch contract.
- Development and dummy Gemfiles pin Recording Studio `~> 7.17` (`v7.17.0`), Flatpack `~> 0.5` (`v0.5.42`), Accessible `~> 0.71` (`v0.71.0`), API `~> 1.34` (`v1.34.0`), Attachable `~> 0.49` (`v0.49.2`), Icons `~> 0.6` (`v0.6.0`), Logs `~> 0.10` (`v0.10.0`), Metrics `~> 0.12` (`v0.12.0`), Moveable `~> 6.2` (`v6.2.0`), Root Switchable `~> 0.23` (`v0.23.0`), Internationalization `~> 0.4` (`v0.4.0`), and Trashable `~> 1.4` (`v1.4.0`). The dummy also pins Admin `~> 2.35` (`v2.35.0`) and Orderable `~> 0.13` (`v0.13.0`). `view_component` stays `~> 4.19`. These pins are development and test dependencies, except the gemspec cache range.
- Dummy API config sets `root_type` to `Workspace` and drops `api_management_authorization_required`.
- `.ruby-version` and `test/dummy/.ruby-version` move to `3.3.14`.
- Security: lockfile-only dependency updates (root: bcrypt 3.1.21 → 3.1.22, debug 1.11.0 → 1.13.3, devise 5.0.1 → 5.0.4, nokogiri 1.19.7 → 1.20.0, puma 7.1.0 → 8.2.1, simplecov 0.22.0 → 1.3.3; dummy: bcrypt 3.1.21 → 3.1.22, bootsnap 1.19.0 → 1.27.1, debug 1.11.0 → 1.13.3, devise 5.0.1 → 5.0.4, image_processing 1.14.0 → 2.3.4, kamal 2.9.0 → 2.13.0, msgpack 1.8.0 → 1.8.8, net-ssh 7.3.8 → 7.3.11, nokogiri 1.19.7 → 1.20.0, puma 8.1.1 → 8.2.1). Dummy `image_processing` pin loosened from `~> 1.2` to `~> 2.0` so the patched 2.x line can resolve.

### Upgrade notes
- Bump to `1.19.0`. No migration. Hosts need cache `~> 0.11`. Hosts on API `1.26` or newer set `config.root_type` (for example `"Workspace"`) and drop `api_management_authorization_required`. Hosts that load Admin `2.34` or newer also pin Orderable. See UPGRADING.
- Compare [v1.18.1...v1.19.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.18.1...v1.19.0).

## [1.18.1] - 2026-12-30

### Fixed
- A public cacheable published page always renders in `I18n.default_locale`. Visitors whose browser language is not the default, and signed-in users whose profile language is not the default on a shared public page, now see the default language in that one cached copy, including the title, meta tags, layout, and `html` lang. A private, preview, or otherwise uncacheable response still uses the visitor's locale.
- Saved HTML is stored only when this request's `HttpCache` decision is public, so a shell-bypass visit cannot save a visitor-locale body for the next public GET.
- The public ETag and the saved-HTML cache key include `I18n.default_locale`, so a pre-1.18.1 translated copy is not reused.

### Upgrade notes
- Bump to `1.18.1`. No migration. After upgrading, purge the public edge cache, including pages that do not use saved HTML. An edge copy can stay translated until `s-maxage` ends, which can be up to a year for press centers. Saved HTML keyed without the default locale is missed and stored again on the next public visit. A host that picks the language from the URL, such as `/de/...`, gets the default language on public cacheable pages. There is no opt-out. See UPGRADING.
- Compare [v1.18.0...v1.18.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.18.0...v1.18.1).

## [1.18.0] - 2026-12-30

### Changed
- **BREAKING:** The gem depends on `recording_studio_cache` `~> 0.10`. Development and dummy Gemfiles pin tag `v0.10.0`. Purge adapters receive `call(batch)`, where `batch` is `{ tags:, purges: }` and each purge keeps `recording_id`, `public_path`, `tags`, `reason`, and `event`.
- A single-recording purge no longer sends the root tag. The root tag stays on `Cache-Tag` headers. A root-wide purge with `scope: :root` still sends the root tag.
- `RecordingStudioPublishable.purge_edge_cache!` and `recording.purge_publishable_edge_cache!` accept `scope: :root` and forward it to `RecordingStudioCache::EdgeCache.purge`. Publishable still calls `purge`. It does not enable `EdgeCache.batch`, `BatchMiddleware`, or `BatchJob`.

### Upgrade notes
- Bump to `1.18.0`. No migration. Hosts need cache `0.10` and a batch-aware adapter. An adapter that still reads `payload[:recording_id]` or `payload[:public_path]` receives a Hash batch and those top-level keys are missing. Read coalesced tags from `batch[:tags]` and per-entry fields from `batch[:purges]`. Pass `scope: :root` when a workspace-wide change must evict the root tag. See UPGRADING.
- Compare [v1.17.2...v1.18.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.17.2...v1.18.0).

## [1.17.2] - 2026-12-30

### Fixed
- When `edge_cache_signed_in_shell` is on, the anonymous published HTML shell always renders in `I18n.default_locale`. Accept-Language, country, and a signed-in profile locale no longer change that cached document. `?_origin=1` and the `recording_studio_locale` cookie still skip the shell and keep the viewer's locale.
- `GET /publishable_viewer/:uuid` treats the shell locale as the default locale while the shell flag is on. A signed-in viewer whose profile locale is not the default gets `reload_origin: true` and the client reloads with `?_origin=1`. A default-locale profile does not reload from locale alone.

### Upgrade notes
- Bump to `1.17.2`. No migration. Hosts with `edge_cache_signed_in_shell` on should expect one default-locale cached shell. Signed-in viewers whose profile locale is not the default reload origin for their language. Hosts that use `publishable_saved_html` with the shell on should run `rebuild_saved_html!` after upgrading, because a non-default-locale shell saved before 1.17.2 can keep being served. See UPGRADING.
- Compare [v1.17.1...v1.17.2](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.17.1...v1.17.2).

## [1.17.1] - 2026-12-29

### Fixed
- Hard-deleting a published recording now purges its public edge-cache path. Publishable rows are immutable, so destroy runs on the publishable child recording. The gem captures `/published/<uuid>/<slug>` (or the type's public path) before that recording is destroyed and calls the existing EdgeCache purge. RecordingStudioCache waits for commit and drops the purge on rollback. Draft and unpublished publishables stay uncached as public pages, so their hard delete purges nothing.

### Upgrade notes
- Bump to `1.17.1`. No migration. Hosts that hard-delete a published recording with `recording.destroy!` now emit one purge payload for the former public path. Trash, restore, and a parent body edit still need `recording.purge_publishable_edge_cache!`. See UPGRADING.
- Compare [v1.17.0...v1.17.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.17.0...v1.17.1).

## [1.17.0] - 2026-12-29

### Added
- `config.edge_cache_signed_in_shell` (default `false`) opts a host into the canonical anonymous HTML shell for public published GET/HEAD requests, including when the browser sends session or remember cookies.
- When that flag is on, a cacheable public page writes public `Cache-Control` through `HttpCachePolicy` / `RecordingStudioCache::EdgeCache`, strips `Set-Cookie`, and omits CSRF meta tags and signed-in markup. `publishable_anonymous_shell?` and `publishable_edge_cache_shell?` tell layouts they are rendering that shell.
- `?_origin=1`, a `recording_studio_locale` cookie, a non-GET/HEAD request, and a private, draft, unpublished, grant-gated, or missing page stay `Cache-Control: private, no-store`.
- `GET /publishable_viewer/:uuid` is the private hydration endpoint. It sits outside `/published/*`, always sends `Cache-Control: private, no-store` and `Vary: Cookie`, and uses the normal Rails session. Signed-out JSON is `{ signed_in: false, csrf_token: null, reload_origin: false, fragments: {} }`.
- `RecordingStudioPublishable.register_viewer_fragment` and `register_viewer_reload_origin` let press kits, press centers, followable, and the host add slot HTML and origin-reload checks.
- `config.viewer_hint_cookie_name` (default `rs_signed_in`) names the non-HttpOnly hint cookie. The `publishable-hydrate` Stimulus controller fetches the viewer endpoint only when that cookie is present. Helpers `publishable_hydrate_root` and `publishable_hydrate_slot` emit the controller and `data-publishable-hydrate-slot` markers.
- `RecordingStudioPublishable::AnonymousShell.active?(request)` is the host contract for `request_actor` and `request_root`. Those hooks must return `nil` on the anonymous shell. Inner public renderers also see a nil `current_user`. Pending flash stays out of the cached HTML. A profile locale the shell did not render returns `reload_origin: true`.

### Upgrade notes
- Bump to `1.17.0`. No migration. Leave `edge_cache_signed_in_shell` false and Phase 1 public pages stay as they were in 1.16.2. Turn the flag on only after the host sets the hint cookie on sign-in, registers any slot fragments, returns `nil` from `request_actor` / `request_root` when `AnonymousShell.active?(request)`, and keeps `publishable_hydrate_root` in any `_default_layout_body_end` override. See UPGRADING.
- Compare [v1.16.2...v1.17.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.16.2...v1.17.0).

## [1.16.2] - 2026-12-24

### Fixed
- After trash, purge path lookup prefers the publishable child whose `trashed_at` matches the parent. If none match, it uses the most recently trashed child (`trashed_at DESC`) instead of the newest `created_at`.

### Upgrade notes
- Bump to `1.16.2`. No migration. Hosts that already call `recording.purge_publishable_edge_cache!` after trash keep the same payload shape. When a parent has more than one trashed publishable child, `public_path` now comes from the child trashed with the parent. See UPGRADING.
- Compare [v1.16.1...v1.16.2](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.16.1...v1.16.2).

## [1.16.1] - 2026-12-24

### Fixed
- Edge-cache purge payloads keep the public URL path after unpublish and trash. `published_url` is empty once a page is offline, so the helper now rebuilds `/published/<uuid>/<slug>` (or the type's public path template) with `Routing.path_for`, including when Trashable has already trashed the publishable child with its parent.
- A live slug change purges both public paths. `RecordingStudioCache::EdgeCache.purge` 0.9.0 accepts one `public_path` string, so Publishable calls it twice: first with the former path from `previous_state.slug`, then with the new path. Each adapter payload stays `{ recording_id:, public_path:, tags:, reason:, event: }`.
- Lifecycle `previous_state` and `current_state` now include `slug` so a host can rebuild those paths.

### Upgrade notes
- Bump to `1.16.1`. No migration. Host purge adapters still read `public_path` as one path string. A slug change now delivers two purge payloads. After unpublish or trash, `public_path` is the former public path instead of `nil`. See UPGRADING.
- Compare [v1.16.0...v1.16.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.16.0...v1.16.1).

## [1.16.0] - 2026-12-24

### Added
- `HttpCachePolicy` accepts `s_maxage:` and `cache_tags:` for a CDN. Browser `Cache-Control` stays the same while `RecordingStudioCache.configuration.edge_cache.enabled` is false.
- When edge cache is enabled, a public live show writes `Cache-Control` and `Cache-Tag` from `RecordingStudioCache::EdgeCache`. Private, preview, signed-in, and error responses stay `private, no-store` and do not get those headers.
- `RecordingStudioPublishable.purge_edge_cache!` and `recording.purge_publishable_edge_cache!` resolve the parent recording, public path, and extra tags, then call `RecordingStudioCache::EdgeCache.purge`. Publishable's subscriber only listens to Publishable's own lifecycle events: `published`, `unpublished`, and `revised`. Those already purge. Trashing or restoring a published parent, and revising parent body content, do not auto-purge. Call `recording.purge_publishable_edge_cache!` after those changes.
- A recordable can add purge tags with `publishable_edge_cache_tags`.
- The gem depends on `recording_studio_cache` `~> 0.9`. Development and dummy Gemfiles pin tag `v0.9.0`.
- Development and dummy Gemfiles pin Recording Studio `v7.16.2` and Flatpack `v0.5.19` so the suites load 7.16.2's default layout. `view_component` stays `~> 4.19`.

### Upgrade notes
- Bump to `1.16.0`. No migration. Leave `edge_cache.enabled` false and public pages stay as they were in 1.15.1. Turn it on, set a purge adapter, and use Recording Studio `>= 7.16.2` or a host layout that calls `publishable_document_security_tags`. See UPGRADING.
- Compare [v1.15.1...v1.16.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.15.1...v1.16.0).

## [1.15.1] - 2026-12-22

### Fixed
- A missing or unpublished `/published/...` HTML request renders a FlatPack empty state inside the resolved public layout, with HTTP 404 and `Cache-Control: private, no-store`. JSON, Turbo Stream, XML, and other non-HTML requests still get a bare 404.

### Upgrade notes
- Bump to `1.15.1`. No migration. HTML visitors now see a 404 page instead of an empty body. Non-HTML 404s stay empty. The page does not print unpublished titles, slugs, or ids. See UPGRADING.
- Compare [v1.15.0...v1.15.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.15.0...v1.15.1).

## [1.15.0] - 2026-12-21

### Added
- `publishable_head_tags` accepts `layout_slots: false`. `layout_slots: true` fills `:document_title`, `:seo_description`, `:og_title`, `:og_description`, `:og_type`, and `:og_url` when those slots are empty, and returns canonical, robots, image, and Twitter tags. The default stays the full tag set from 1.14.0.
- On Preview, `layout_slots: true` fills `:document_title` when it is empty and still returns `noindex,nofollow`.
- Action View includes `publishable_head_tags` and `publishable_document_title`.

### Upgrade notes
- Bump to `1.15.0`. No migration. Leave the argument off and 1.14.0 output stays. Pass `layout_slots: true` from a view on Recording Studio's default layout. See UPGRADING.
- Compare [v1.14.0...v1.15.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.14.0...v1.15.0).

## [1.14.0] - 2026-12-21

### Added
- `seo_head_tags` emits SEO and social tags for a static page that has no publishable record. Host views and mounted engines can call it. The engine includes it on Action View.
- `publishable_head_tags` and `seo_head_tags` share one tag renderer. Live records keep `og:type` `"article"`. Static pages default to `"website"`.
- On Recording Studio's default layout, `seo_head_tags` fills `:document_title`, `:seo_description`, `:og_title`, `:og_description`, `:og_type`, and `:og_url`, and returns only the tags that layout does not already write. `layout_slots: false` or `standalone: true` returns the full tag set.

### Upgrade notes
- Bump to `1.14.0`. No migration. `publishable_head_tags` stays as it was in 1.13.0. Call `seo_head_tags` from a static page view. See UPGRADING.
- Compare [v1.13.0...v1.14.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.13.0...v1.14.0).

## [1.13.0] - 2026-12-20

### Added
- `Publishable.to` accepts `reload: true`. After a successful inline publish, unpublish, or modal save, the host page reloads so the rest of the screen can catch up. The default stays the Turbo Stream update of the publish control.
- `QuickActions::Component` and `ListComponent` accept `reload:` to turn that reload on or off for one control. A per-render value wins over the type.

### Upgrade notes
- Bump to `1.13.0`. No migration. Leave `reload` off and inline publish stays as it was in 1.12.1. A denial still toasts and does not reload. After a reload that made the page live, the after-publish toast or modal still runs. See UPGRADING.
- Compare [v1.12.1...v1.13.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.12.1...v1.13.0).

## [1.12.1] - 2026-12-20

### Fixed
- A button group phone menu no longer renders the Schedule, SEO, and Social modals a second time. The phone rows open the wide dropdown's modals. The phone list still collapses, and Turbo still refreshes it after publish or unpublish.

### Upgrade notes
- Bump to `1.12.1`. No migration. Phone menu rows now use the dropdown modal ids (`…-dropdown-schedule`, `…-dropdown-search`, `…-dropdown-social`). A standalone `ListComponent` still uses its own list modal ids. See UPGRADING.
- Compare [v1.12.0...v1.12.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.12.0...v1.12.1).

## [1.12.0] - 2026-12-20

### Added
- A recordable can opt in to a saved copy of its live anonymous HTML with `publishable_saved_html`. The copy is stored through RecordingStudioCache. `expires_in` sets how long it lasts. `nil` keeps it until a rebuild or a delete.
- `RecordingStudioPublishable.rebuild_saved_html!(recording)` and `recording.rebuild_publishable_saved_html!` delete the saved copy and rebuild it in the background.
- Publish, unpublish, a live publishable revision, and `WindowTransitionJob` enqueue that same rebuild. An embargo lift does not. The recordable or an integration calls the trigger when the embargo lifts.

### Upgrade notes
- Bump to `1.12.0`. No migration. Leave `publishable_saved_html` off and public pages stay as they were in 1.11.1. Saved HTML needs RecordingStudioCache on the host. Press Kits need their own follow-up to opt in and call the trigger. See UPGRADING.
- Compare [v1.11.1...v1.12.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.11.1...v1.12.0).

## [1.11.1] - 2026-12-20

### Fixed
- A public published page or preview requested as JSON, Turbo Stream, XML, or plain text returns 406 Not Acceptable when that format has no template. HTML still renders, and a missing type-specific HTML template still falls back to the gem page.

### Upgrade notes
- Bump to `1.11.1`. No migration. A request for a public page or preview in a format with no template now returns 406 instead of 500. HTML is unchanged. See UPGRADING.
- Compare [v1.11.0...v1.11.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.11.0...v1.11.1).

## [1.11.0] - 2026-12-19

### Added
- `Publishable.to` accepts `defaults:` with `title`, `description`, `image`, and `site_name`. Each value is a string or a callable that receives the parent recording. On a live page, blank SEO and social fields use those values.
- `config.site_name` and `config.default_social_image` are global fallbacks. A per-type value wins. The image is a URL or a callable. Both default to nil.

### Fixed
- `og:title` and `twitter:title` use `seo_title` when `social_title` is blank.

### Upgrade notes
- Bump to `1.11.0`. No migration. Leave `defaults` unset and pages stay as they were in 1.10.0, except `og:title` now uses `seo_title` when the social title is blank. Default callables run only while the recording is live. See UPGRADING.
- Compare [v1.10.0...v1.11.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.10.0...v1.11.0).

## [1.10.0] - 2026-12-10

### Added
- A host can say what happens after a person's own publish makes a page live. On `Publishable.to`, `toast: true` shows "Published." and `toast: "It's up."` shows that line. `modal: :share` opens the share sheet with the live public URL. `modal:` can also be a callable that returns a host path, loaded in a Flatpack navigable modal. Toast and one modal can combine. When both are set, the toast waits until the modal closes. A type that omits both is unchanged.
- JSON, API, and MCP responses include `just_published`. It is true only when that call made the recording live.

### Upgrade notes
- Bump to `1.10.0`. No migration. Leave `toast` and `modal` off and publishing looks the same as 1.9.0. A plain HTML publish that reaches the success page shows the modal there, and the toast after the modal closes. Inline Turbo does the same in that response. A toast with no modal still shows immediately. A modal save that makes the page live closes the screen, then opens the after-publish modal. The publish line waits until that modal closes. With no toast configured, the screen still closes on "Saved." Scheduled go-lives, drafts, unpublish, SEO, social, republish, and a denied publish do not. See UPGRADING.
- Compare [v1.9.0...v1.10.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.9.0...v1.10.0).

## [1.9.0] - 2026-12-10

### Added
- Hosts can refuse a new publish or a new schedule with a Recording Studio gate named `publishable.publish`. The check runs before publish now, a new or changed go-live time, and republish. Unpublish, unschedule, SEO, and social edits are not part of the gate. With no checks registered, publishing is unchanged.

### Fixed
- A modal denial shows the reason once, inside the modal. The same text is not also flashed as a toast. Publish now on the page still toasts.

### Upgrade notes
- Bump to `1.9.0`. No migration. Requires Recording Studio `7.8` or later. Register a check with `RecordingStudio.register_gate("publishable.publish", "paid_plan")`. A denial writes nothing. See UPGRADING for the paid-plan example and the HTML, modal, JSON, and API responses.
- Compare [v1.8.1...v1.9.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.8.1...v1.9.0).

## [1.8.1] - 2026-12-10

### Fixed
- A failed inline publish or unpublish appends a Flatpack toast. A rescued save says "Couldn't publish. Please try again." The exception class, message, and backtrace stay in the log. The toast closes an open phone menu so it does not cover the rows. The quick-actions alert slot is gone.
- `Publishables::Update` logs a rescued exception with its class, message, and the first backtrace lines, then returns a failure.
- `QuickActions::Component#menu_row` supplies the collapsed publish line for a button group's phone menu. The line does not repeat the dropdown ids. Publish still submits from that row.

### Upgrade notes
- Bump to `1.8.1`. No migration. Drop a host rule that targeted `.publishable-quick-actions-alert`. Failures show a toast instead. Reload Flatpack JavaScript so the toast controller is present. The gem still does not call `register_page_nav`.
- Compare [v1.8.0...v1.8.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.8.0...v1.8.1).

## [1.8.0] - 2026-12-08

### Added
- `config.screens_in_modal`, default `false`. Set it to `true` and Schedule, SEO, and Social open in Flatpack navigable modals from the publish control. A save from the modal closes it, shows "Saved.", and updates the status and the publish control. A validation error stays on that screen. Direct URLs stay full pages.

### Changed
- The schedule screen reads the browser time zone and shows the empty unpublish placeholder in `publishable_schedule_controller`. The schedule view no longer has an inline script.
- Flatpack is required at `0.2.27` or later.

### Upgrade notes
- Bump to `1.8.0`. No migration. Install Flatpack `0.2.27` or later and reload its JavaScript. Leave `screens_in_modal` unset and every screen stays a page, links included. Set it to `true` to open Schedule, SEO, and Social in modals. No host layout change. The gem's importmap pin for `publishable_schedule_controller` is already preloaded on the `application` entry.
- Compare [v1.7.5...v1.8.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.5...v1.8.0).

## [1.7.5] - 2026-12-08

### Fixed
- Preview of a recording with no publishable child renders the draft page for an owner, an editor, or an admin. A view-only person and a signed-out visitor get 404. The preview request does not create a publishable child. Previews of recordings that already have a publishable child stay the same.

### Upgrade notes
- Bump to `1.7.5`. No migration. A never-published recording, including a duplicate that skipped the publishable child, opens the draft preview for people who can edit it. View-only access still gets 404 on that preview.
- Compare [v1.7.4...v1.7.5](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.4...v1.7.5).

## [1.7.4] - 2026-12-07

### Fixed
- Loading a set of publishable recordables, or their parent recordings, no longer repeats the newest-parent lookup, the publishable-child lookup, the publishable row lookup, `currently_published?`, `published?`, or `published_url` once per recording.

### Upgrade notes
- Bump to `1.7.4`. No migration. A request that loads a set shares those reads. Publish, unpublish, and `reload` read again. Nothing is stored in `Rails.cache`.
- Compare [v1.7.3...v1.7.4](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.3...v1.7.4).

## [1.7.3] - 2026-12-04

### Fixed
- The 200 OpenAPI schema for `publish`, `unpublish`, and `update_publishable` is an object with the existing `PublishableSnapshot` properties. Claude's strict `tools/list` requires `type: object` at the top of that schema.

### Upgrade notes
- Bump to `1.7.3`. No migration. MCP catalogs that list these actions pick up the object type on the next API reload.
- Compare [v1.7.2...v1.7.3](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.2...v1.7.3).

## [1.7.2] - 2026-12-03

### Added
- `RecordingStudioPublishable::Api.override_openapi` accepts optional `tag_suffix`. That string is stored on the per-type overlay and merged onto the hash from `Api.openapi_for(action:, type:)`, so Recording Studio API OpenAPI and MCP catalogs can group the action as `"<owner> <suffix>"`. Title and description stay optional. A call with no title, description, or tag_suffix still clears the overlay. A call that passes only `tag_suffix` stores that suffix and leaves the generic title and description in place.

### Upgrade notes
- Bump to `1.7.2`. No migration. Hosts that want a docs-sidebar group pass `tag_suffix:` on `override_openapi`. Hosts that only set title and description do not need to change.
- Compare [v1.7.1...v1.7.2](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.1...v1.7.2).

## [1.7.1] - 2026-12-02

### Fixed
- The publish dropdown lines up with the other buttons in an outlined Flatpack button group. The control is an inline flex row. A blank alert is not rendered, so it does not add a line box above the trigger. The label is one row, with no extra inner span. After the page connects, the dropdown still has an alert hook above the trigger for a later turbo update.

### Upgrade notes
- Bump to `1.7.1`. No migration. Rebuild host Tailwind so the new layout utilities are in the stylesheet.
- Compare [v1.7.0...v1.7.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.7.0...v1.7.1).

## [1.7.0] - 2026-11-30

### Added
- `recording_studio_publishable_publishables.first_published_at` stores the first time a publishable went live. A save sets it when the row is published and the window is open. The value is `publish_at` when that time is present and already due, and the current time when `publish_at` is blank. A future `publish_at` stays empty until `WindowTransitionJob` runs at go-live, which stores `publish_at`. Unpublish, republish, reschedule, and edits leave the stored time in place. `update_publishable` and the publish form do not accept this field. `publishable_public_read` and the publish, unpublish, and `update_publishable` JSON include it.

### Upgrade notes
- Bump to `1.7.0`. Run the new migration. It adds a nullable `first_published_at` datetime and an index on `recording_studio_publishable_publishables`. There is no backfill. A row that is already live stays empty until the next save while it is live, or until a scheduled go-live job runs.
- `publishable_public_read` gains `first_published_at`. The same key is on the publish, unpublish, and `update_publishable` JSON. It is output only.
- Compare [v1.6.2...v1.7.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.6.2...v1.7.0).

## [1.6.2] - 2026-11-23

### Fixed
- `Publishables::Update` saves a cleaned slug. `My Slug` is stored as `my-slug`. `Bad Slug!!` is stored as `bad-slug`. When cleaning leaves nothing, the slug is `recording-` plus the first 8 characters of the parent recording id. The web form and `update_publishable` both use this write. A slug is not rejected.

### Upgrade notes
- Bump to `1.6.2`. No migration. Slugs already stored stay as they are until the next update.
- Compare [v1.6.1...v1.6.2](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.6.1...v1.6.2).

## [1.6.1] - 2026-11-23

### Fixed
- Canonical and `og:url` keep an absolute public URL. A relative path still gets the request host. A blank URL stays blank.
- `published_url` is computed on each call. A held recordable returns nil, then the URL after publish, then nil after unpublish, expiry, or trash. A future `publish_at` stays nil until that time.

### Upgrade notes
- Bump to `1.6.1`. No migration.
- Compare [v1.6.0...v1.6.1](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.6.0...v1.6.1).

## [1.6.0] - 2026-11-23

### Added
- Optional `config.warnings_for` callback. It receives `recording:` and `action:` and returns an array of strings. With nothing registered, `RecordingStudioPublishable.warnings_for` returns `[]`.
- A successful `publish`, `unpublish`, or `update_publishable` API or MCP response includes a `warnings` key only when that array is not empty. Other payload keys are unchanged.
- The publish UI shows those strings on the JSON transition response, the status-updated notice, the inline and turbo-stream success path, and the published success page.

### Upgrade notes
- Bump to `1.6.0`. No migration. No change unless a type or host gem sets `config.warnings_for`.
- Leave the callback unset and notices, redirects, and JSON bodies stay the same.
- Compare [v1.5.0...v1.6.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.5.0...v1.6.0).

## [1.5.0] - 2026-11-19

### Changed
- Development and dummy Gemfiles pin Recording Studio `~> 7.8` (`v7.8.0`), Flatpack `~> 0.2` (`v0.2.0`), API `~> 1.21` (`v1.21.2`), Accessible `~> 0.58` (`v0.58.0`), Attachable `~> 0.34` (`v0.34.0`), Cache `~> 0.8` (`v0.8.0`), Icons `~> 0.5` (`v0.5.0`), Logs `~> 0.9` (`v0.9.0`), Metrics `~> 0.10` (`v0.10.0`), Moveable `~> 6.1` (`v6.1.0`), Root Switchable `~> 0.17` (`v0.17.0`), and Trashable `~> 1.3` (`v1.3.0`). The dummy also pins Admin `~> 2.20` (`v2.20.0`). Internationalization stays `v0.3.1`. `view_component` stays `~> 4.19`. Gemspec floors are unchanged.
- The dummy import map no longer pins `flat_pack/heroicons`. The unused heroicons controller is gone. Icons in the dummy and in these tests are the server-rendered SVG.

### Upgrade notes
- Bump to `1.5.0`. No Publishable migration.
- Hosts MUST run the Recording Studio 7.4, 7.5 and 7.7 migrations if they have not.
- flat_pack 0.2.0 is supported; hosts moving to 0.2 must remove the manual `flat_pack/heroicons` importmap pin and any `flat-pack--icon` controller registration.
- Compare [v1.4.0...v1.5.0](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.4.0...v1.5.0).

## [1.4.0] - 2026-11-19

### Added
- A recordable may define `publishable_description`. Head tags and `SharePreview` use it when the saved description fields are blank. Publishable does not guess which field holds the body.
- The meta description, when SEO is enabled for that type, uses the `description:` argument, then `seo_description`, then `publishable_description`.
- `og:description`, `twitter:description`, and `SharePreview` use the `social_description:` argument, then `social_description`, then `seo_description`, then `publishable_description`. `SharePreview` has no keyword argument, so it starts at `social_description`.
- The recordable string drops `script` and `style` text, then the remaining HTML tags. It is squished and truncated to 160 characters on a word boundary. A blank result or a raised error becomes no description.
- The dummy `Article` returns `excerpt` from `publishable_description`.

### Upgrade notes
- Bump to `1.4.0`. No migration. The method is optional.
- A type that does not define `publishable_description` keeps the same head tags when `social_description` is present. It still omits description tags when `social_description` and `seo_description` are both blank.
- `og:description` and `twitter:description` now fall back to `seo_description` when `social_description` is blank. `SharePreview` already did that, and now also falls back to `publishable_description`.
- Preview, draft, scheduled, and unpublished pages do not call `publishable_description`.

## [1.3.2] - 2026-11-19

### Changed
- Development and dummy Gemfiles pin Recording Studio `v7.7.2`, Flatpack `v0.1.380`, API `v1.19.0`, Accessible `v0.55.0`, Attachable `v0.33.2`, Cache `v0.7.1`, Icons `v0.4.2`, Logs `v0.8.2`, Metrics `v0.9.2`, Moveable `v6.0.3`, Root Switchable `v0.16.1`, and Trashable `v1.2.3`. The dummy also pins Admin `v2.19.1` and Internationalization `v0.3.1`.
- `view_component` is `~> 4.19` in both Gemfiles. Gemspec floors are unchanged.
- The dummy adds `config/recording_studio_api.yml`, API migration `20261117000024_add_owner_to_recording_studio_api_api_clients`, and API migration `20261019000021_add_arrival_and_latency_bucket_to_api_request_logs`. The dummy does not copy the Recording Studio 7.4, 7.5, or 7.7 migrations.
- The dummy requires `recording_studio_trashable/query` so Recording Studio 7.7 `kept` still hides trashed rows. The Trashable engine stays unloaded.

### Upgrade notes
- Bump to `1.3.2`. No Publishable migration.
- Hosts MUST run the Recording Studio 7.4, 7.5 and 7.7 migrations.
- Hosts that hide trashed rows through `kept` load `recording_studio_trashable/query` (or the Trashable engine). Recording Studio 7.7 does not apply that filter on its own.
- Compare [v1.3.1...v1.3.2](https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.3.1...v1.3.2).

## [1.3.1] - 2026-11-18

### Changed
- `config/importmap.rb` pins `publishable_share_controller` and `publishable_quick_actions_controller` with `preload: "application"`. The `application` entry still modulepreloads both controllers. Another entry, such as `landing`, does not.

### Upgrade notes
- Bump to `1.3.1`. No migration. No public API change.
- Hosts that load the `application` entry keep the same modulepreload links for these two controllers. A host entry other than `application` no longer modulepreloads them. The pins stay in the import map. An application page that eager-loads `controllers` still fetches them.

## [1.3.0] - 2026-11-18

### Added
- `Recording#publishable_public_read` returns `status`, `slug`, `publish_at`, `unpublish_at`, `public_path`, and `public_url`.
- `publish`, `unpublish`, and `update_publishable` include `public_path` and `public_url` on the snapshot. The snapshot reads those fields from `publishable_public_read`.
- `public_path` is the public page path for a live recording. It uses the publishable child recording id and the slug.
- `public_url` is the absolute URL for that path when `Rails.application.routes.default_url_options` has a host. It is empty when that host is missing.
- `public_path` and `public_url` are empty unless the recording is live. A draft, a future `publish_at`, an `unpublish_at` that has arrived, and a trashed parent or publishable child leave both empty.

### Upgrade notes
- Bump to `1.3.0`. No migration. The 200 bodies for `publish`, `unpublish`, and `update_publishable` gain `public_path` and `public_url`. Input fields are unchanged.
- Set `Rails.application.routes.default_url_options` to a host, for example `{ host: "press.example.com", protocol: "https" }`, so `public_url` is absolute outside a request. Mailer `default_url_options` is a separate setting.
- Show and list payloads can call `recording.publishable_public_read` for the same six fields.

## [1.2.1] - 2026-11-17

### Changed
- Public MCP copy for `publish`, `unpublish`, and `update_publishable`. Summaries, action descriptions, and `update_publishable` input field descriptions follow the Press Center MCP style. Action names, fields, and handlers did not change.

### Upgrade notes
- Bump to `1.2.1`. No migration. MCP and OpenAPI text for this gem's publish actions changed. Action names and fields did not.

## [1.2.0] - 2026-11-17

### Added
- `publishable_http_cache(request)` on a recordable. Return nil, or leave the method off, and the response is `Cache-Control: private, no-store`. Return `RecordingStudioPublishable::HttpCachePolicy` (`public`, `max_age`, `stale_while_revalidate`, `etag`, `vary`) to allow a shared cache of the live show.
- The gem loads the session and sets `Current.actor` from the signed-in user when that attribute is still blank, then calls the hook. The hook can read `Current.actor`. It is nil for an anonymous request.
- The gem calls that method only after the show is live. A missing, draft, scheduled, unpublished, or preview request does not call it. Those responses send `Cache-Control: private, no-store`.
- A public policy sets `Cache-Control` (`public`, `max-age`, and `stale-while-revalidate` when that value is present), `Vary` (`Accept-Encoding` when `vary` is blank), and a strong `ETag`. The etag mixes the policy `etag` with the publishable id, status, slug, `publish_at`, `unpublish_at`, and `updated_at`. A matching `If-None-Match` returns 304 before the inner controller runs. The gem skips the session write and strips `Set-Cookie`.
- A public policy drops a nonce-based `Content-Security-Policy` response header and the nonce. `publishable_document_security_tags` still omits `csrf_meta_tags` and `csp_meta_tag` on that response.
- A public policy strips `Set-Cookie`. Host filters that set cookies can be skipped in the host's own setup.

### Changed
- The share sheet id is derived from the publishable recording id, or the parent recording id when there is no publishable child. It no longer uses a random value.
- The gem layout and the dummy public layout call `publishable_document_security_tags`. The dummy `Article` opts into the cache. `Page` stays private.

### Upgrade Notes
- Install Publishable `1.2.0`. No migration.
- Define `publishable_http_cache` only on recordables whose public HTML is the same for every anonymous visitor. Return nil, or leave it undefined, and the response is `private, no-store`. Read `Current.actor` in the hook when a signed-in viewer should stay private.
- In the public layout, replace `csrf_meta_tags` and `csp_meta_tag` with `publishable_document_security_tags`. A public policy also drops a nonce-based `Content-Security-Policy` response header.
- Host filters that set cookies are stripped on a public cached page. Skip those filters in the host's own setup when they also change the HTML.

## [1.1.0] - 2026-11-16

### Changed
- The gemspec requires `recording_studio_api` `>= 1.1`, `< 2.0`. Recording Studio stays `>= 7.0`, `< 8.0`. API 1.1 requires Recording Studio `>= 7.1.0`, `< 8.0`.
- Development and dummy Gemfiles pin API `v1.1.0`, Recording Studio `v7.1.0`, Flatpack `v0.1.376`, and Attachable `v0.31.0`. Attachable 0.31.0 requires API `>= 1.1.0`, `< 2.0`, Flatpack `>= 0.1.376`, and Metrics `>= 0.9.0`. Moveable `v5.0.0`, Trashable `v0.17.0`, Accessible `v0.44.0`, Logs `v0.8.0`, Metrics `v0.9.0`, Cache `v0.6.3`, Admin `v2.16.0`, Icons `v0.2.1`, Root Switchable `v0.15.1`, and Internationalization `v0.2.3` stay on their current tags.
- Capability actions register on each API from `RecordingStudioApi.configuration.each_api`. The path that omitted `api:` is gone.
- The dummy no longer defines `RecordingStudio::Access.roles` for API 0.5.6.
- The social image modal passes `picker_url` into Attachable's image picker. Attachable uses that local as the search endpoint.

### Upgrade Notes
- Install Publishable `1.1.0`. Bump Recording Studio API to `1.1.0` or newer, below 2, and Recording Studio to `7.1.0` or newer, below 8. No Publishable migration.
- API 1.1 still requires Accessible `>= 0.44.0`, `< 1.0`, Logs `>= 0.8.0`, `< 1.0`, Metrics `>= 0.9.0`, `< 1.0`, and Moveable `>= 5.0`, `< 6.0`. Trashable is `>= 0.17.0`, `< 2.0`. Publishable does not depend on those gems.
- `publish`, `unpublish`, and `update_publishable` still read `context.recording`. API 0.26 resolves that recording before the handler runs. A trashed, foreign, or wrong-type id is 404.

## [1.0.0] - 2026-11-15

### Removed
- `RecordingStudioPublishable::Hooks`.
- `RecordingStudioPublishable::Services::BaseService`.
- `RecordingStudioPublishable.configuration.hooks`.
- The `:hooks_registered` key on `RecordingStudioPublishable.configuration.to_h`.
- Engine calls that ran `:before_initialize`, `:on_configuration`, and `:after_initialize` on that registry.

### Changed
- `Update`, `Transition`, `EnsureChild`, and `Resolve` inherit `RecordingStudio::Services::BaseService`.
- `.call` still returns an object with `success?`, `failure?`, `value`, `error`, `errors`, `on_success`, `on_failure`, and `value!`. That object is `RecordingStudio::Services::BaseService::Result`.
- Those services run `before_service`, `after_service`, and `around_service` on `RecordingStudio.configuration.hooks`.
- `RecordingStudioPublishable.subscribe` and the ActiveSupport notification names are unchanged.

### Upgrade Notes
- Install Publishable `1.0.0`. No migration. No alias.
- Delete references to `RecordingStudioPublishable::Hooks`, `RecordingStudioPublishable::Services::BaseService`, and `RecordingStudioPublishable.configuration.hooks`.
- Register service hooks on `RecordingStudio.configuration.hooks`. Filter on the Publishable service class. Core runs the same hooks for every gem.
- `before_service` receives the service class and the arguments. `after_service` receives the service class and the result. `around_service` receives the service instance and the next block.
- Stop reading `:hooks_registered` from `configuration.to_h`.
- Terms and conditions. Move `SoleLive` (`after_service`, latch `:recording_studio_terms_sole_live`), `OutlinePublish` (`around_service`, latch `:recording_studio_terms_outline_publish`), and `Published` (latch `:recording_studio_terms_published`) onto Core's registry. Leave `subscribe(:published)` in place.
- Broadcasts. Move `subscribe_publishable_writes!` (`after_service`) and `SentPublishableLock` (`around_service` on `Update` and `Transition`) onto Core's registry. Keep the service-class filter. The hook now sees every service.

## [0.19.0] - 2026-11-15

### Added
- `Recording.currently_published` selects recordings whose kept publishable child is inside `Publishable.currently_published`. The recording itself must be kept. The scope is chainable.

### Changed
- `published`, `scheduled`, `draft`, `unpublished`, and `indexable` follow the newest kept parent recording and that parent's kept publishable child. `published` now requires the parent to be kept. `indexable` rejects a canonical URL with no host.
- `published?`, `currently_published?`, and `indexable?` on recordings and recordables use that same rule. `indexable_url` hides a robots value that contains `noindex`, including `noindexable`. `indexable?` still checks in Ruby that the public URL resolves.

### Upgrade Notes
- Install Publishable `0.19.0`. No migration. No new column.
- Nothing new becomes public. Some rows drop out of public lists.
- A recordable whose parent recording is trashed drops out of `published`, `scheduled`, `draft`, `unpublished`, and `indexable`. `indexable` already required a kept parent.
- A recordable that matched through an older parent drops out unless the newest kept parent matches. An older recording can still be `currently_published` when its own child is live.
- A canonical value such as `http://`, `https://`, or `http:///path` drops out of `indexable`. `indexable?` already rejected those.
- A robots value that contains the letters `noindex` but not as a whole token, such as `noindexable`, stays out of `indexable`. `indexable_url` now follows that rule.
- A trashed recording is no longer `currently_published?` or `published?`. `recording.indexable?` is true only for the newest kept parent of an indexable recordable.
- `Page.indexable` does not check that the public URL resolves. Call `indexable?` or `indexable_url` on the rows you render.

## [0.18.1] - 2026-11-15

### Changed
- The gemspec requires `recording_studio_api` `>= 0.24`, `< 1.0` and raises `flat_pack` to `>= 0.1.341`. Recording Studio stays `>= 7.0`, `< 8.0`.
- Development and dummy Gemfiles and lockfiles pin API `v0.24.0`, Moveable `v5.0.0`, Trashable `v0.17.0`, Accessible `v0.44.0`, Logs `v0.8.0`, and Metrics `v0.9.0`. Core stays `v7.0.0`. Attachable `v0.23.0`, Cache `v0.6.3`, Admin `v2.16.0`, Icons `v0.2.1`, Root Switchable `v0.15.1`, Internationalization `v0.2.3`, and Flatpack `v0.1.366` stay on their current tags.
- Removed the dummy `recording_studio_trashable_kept_sql` bridge. API 0.24 and Admin 2.16 no longer call that method.

### Upgrade Notes
- Install Publishable `0.18.1`. Recording Studio API must be `0.24.0` or newer, below 1. Flatpack must be `0.1.341` or newer. No migration.
- API 0.24 also requires Accessible `>= 0.44.0`, `< 1.0`, Logs `>= 0.8.0`, `< 1.0`, Metrics `>= 0.9.0`, `< 1.0`, Moveable `>= 5.0`, `< 6.0`, and Trashable `>= 0.17.0`, `< 1.0`. Publishable does not depend on those gems.

## [0.18.0] - 2026-11-15

### Changed
- Requires `recording_studio` `>= 7.0`, `< 8.0`. Development and dummy Gemfiles pin Recording Studio `v7.0.0`.
- `RecordingStudioPublishable::Publishable` declares `one_per_parent: true`. A second publishable recording under the same parent raises `RecordingStudio::SlotTaken`. A trashed child still holds the slot. `EnsureChild` returns the kept child when the slot is already taken, and fails when the only child is trashed.
- Removed `PublishableChildIndex` and `index_rs_publishable_child_per_parent`. `DropPublishableChildPerParentIndex` drops that index. The dummy runs `recording_studio:single_child_index` and keeps `index_recording_studio_recordings_on_single_child`.
- Development and dummy Gemfiles pin Accessible `v0.43.1`, Trashable `v0.16.1`, and Root Switchable `v0.15.1`. The dummy pins Admin `v2.16.0` and Internationalization `v0.2.3`. API, Attachable, Cache, Metrics, Logs, Moveable, and Icons stay on their current tags.
- Dummy seeds create the workspace root with `RecordingStudio.create_root_recording!`. The workspace switcher still looks roots up with `root_recording_for`.

### Upgrade Notes
- Install Publishable `0.18.0` and Recording Studio `7.0.0` or newer, below 8. Copy migrations and migrate on a direct database connection. `DropPublishableChildPerParentIndex` drops `index_rs_publishable_child_per_parent` with `CONCURRENTLY`. Then run `bin/rails generate recording_studio:single_child_index` and migrate. Do not keep the old index beside core's. The generated index counts trashed rows. Seeds that created a root by calling `root_recording_for` now call `create_root_recording!`. Details are in `UPGRADING.md`.

## [0.17.0] - 2026-11-14

### Security
- The social image picker uploads through Attachable's `recording_direct_uploads_path`, which authorizes `:upload` and runs `DirectUpload.prepare!`. The current preview uses `attachment_preview_file_path` with the `social_share` variant, the same helper as `resolved_social_image_url`. The social form no longer references `/rails/active_storage/direct_uploads` or `/rails/active_storage/blobs`.
- The dummy upload page uses `recording_direct_uploads_path` for the same direct-upload endpoint.

### Upgrade Notes
- Install Publishable `0.17.0`. No migration. Active Storage tables are still required for attachment bytes. This gem does not add an Attachable dependency.
- Hosts that copied `publishables/social` should point the image picker `direct-upload-url` at `recording_studio_attachable.recording_direct_uploads_path(publishable_recording)` and the preview `src` at `recording_studio_attachable.attachment_preview_file_path(attachment_recording, variant_name: :social_share)`.
- After every screen stops calling `rails_direct_uploads_path` and `rails_blob_path`, set `config.active_storage.draw_routes = false` so signed-out visitors cannot create blobs through Rails' default direct-upload route.

## [0.16.0] - 2026-11-14

### Changed
- Publish queries use `RecordingStudio::Recording.kept` and `RecordingStudio.kept_sql`. `RecordingStudioPublishable::TrashedAt` is removed, along with the column check that skipped `trashed_at` SQL when the column was absent.
- The gemspec requires `recording_studio` `~> 6.14`, `>= 6.14.0`. Development and dummy Gemfiles pin Recording Studio `v6.14.0`. Publishable does not depend on Trashable, so the gemspec does not pin it.
- Development and dummy Gemfiles pin Recording Studio `v6.14.0`, Flatpack `v0.1.366`, Accessible `v0.42.0`, Attachable `v0.23.0`, Cache `v0.6.3`, Metrics `v0.8.0`, Root Switchable `v0.15.0`, and Trashable `v0.16.0`. Development also pins API `v0.23.1`, Logs `v0.7.4`, Moveable `v4.1.1`, and Icons `v0.2.1` so Bundler can resolve the gemspec's `recording_studio_api` `~> 0.23`. The dummy also pins API `v0.23.1`, Admin `v2.13.0`, Internationalization `v0.2.2`, Logs `v0.7.4`, Moveable `v4.1.1`, and Icons `v0.2.1`.
- The dummy copies Recording Studio 6.9 migration `20261114090000_add_root_recording_id_to_recording_studio_events` so events store `root_recording_id`.
- Removed `test/support/widen_recording_studio_requirement.rb`. These pins accept Recording Studio 6.x. Internationalization `v0.1.2` still required `recording_studio` `~> 4.2`, so the dummy pins `v0.2.2` (`>= 6.1`, `< 7`). Recording Studio API stays `~> 0.23`.
- The dummy no longer registers `RecordingStudioAttachable::Library` or `Placement`. Attachable 0.18.0 moved those types out of the gem.
- The dummy sets `config.allow_unauthorized_writes` so Recording Studio 6.5 still accepts the test host's open writes.

### Upgrade Notes
- Install Publishable `0.16.0`. Recording Studio must be `6.14.0` or newer. No migration.
- Stop calling `RecordingStudioPublishable::TrashedAt`. Use `RecordingStudio::Recording.kept` for relations and `RecordingStudio.kept_sql` for a join alias.
- Publishable no longer hides trashed recordings on its own. Trashable `0.16.0` registers the kept filter. This gem does not depend on `recording_studio_trashable`, so the gemspec does not pin it. Development and the dummy pin `v0.16.0`. The dummy defines `Recording.recording_studio_trashable_kept_sql` as `RecordingStudio.kept_sql` because pinned API and Admin still call the removed method.
- The unique publishable-child index is unchanged. It still mentions `trashed_at` only when that column is already on `recording_studio_recordings`.

## [0.15.0] - 2026-11-13

### Added
- `RecordingStudioPublishable::Api.override_openapi(type:, action:, title:, description:)` sets OpenAPI title and description for one recordable type without changing Publishable's shared `ACTIONS` copy or other types. `Api.openapi_for(action:, type:)` returns the merged document for that type. Capability actions pass that lookup as `openapi_for:` so Recording Studio API 0.23+ OpenAPI and MCP catalogs use the per-type copy.

### Changed
- `publish` on a parent that is already live returns the existing publishable child and leaves `publish_at` and `unpublish_at` unchanged.
- `unpublish` on a parent that is already draft and not scheduled succeeds with no write, no `updated_at` change, and no `EnsureChild` child. A scheduled parent (published with a future `publish_at`) still becomes draft and clears both times.
- `update_publishable` field descriptions in `PublishableSnapshot::FIELDS` use the approved wording. The 200 snapshot schema is unchanged. An update with no changes still saves.

### Upgrade Notes
- Install Publishable `0.15.0`. No migration.
- Repeat `publish` on a live recording is now a no-op. Repeat `unpublish` on an unpublished recording is now a no-op, including when there is no publishable child. `update_publishable` still revises on an empty or unchanged call.
- Hosts that need type-specific OpenAPI title and description call `RecordingStudioPublishable::Api.override_openapi` after the gem registers its actions. Shared `ACTIONS` copy stays generic. Recording Studio API must be `~> 0.23` so OpenAPI and the MCP catalog merge that overlay.

## [0.14.0] - 2026-11-12

### Added
- `publishable_share_button(recording, **overrides)` renders a Flatpack share control for a recording that is live right now. `mode: :copy` (the default) copies the absolute public page URL. `mode: :modal` opens a share sheet with a title and description preview, a primary "Copy link" button, a device share action when `navigator.share` exists, and LinkedIn, X, Facebook, and Email links. Every copied value and destination uses `publishable_public_path` / `publishable_public_url` plus the request base URL or the configured host. Drafts, future `publish_at`, expired `unpublish_at`, trashed children, recordings that are not publishable, and recordings with no public URL render nothing. The trigger defaults to icon-only, secondary, md, with the `arrow-up-tray` icon and the translated "Share" label. Per-call arguments win over `config.share_button`, which wins over those defaults. `config.share_button` accepts `mode`, `modal_size` (Flatpack modal size, default `sm`), and `destinations` (`copy`, `native`, `linkedin`, `x`, `facebook`, `email`).

### Upgrade Notes
- Install Publishable `0.14.0`. No migration.
- Call `publishable_share_button(recording)` on a public page or inside an embed. It is mixed into every view. Replace a private share button (presskits `share_button`) with this helper. Do not point it at the current page, an embed URL, or a preview URL.
- App-wide defaults go in `config.share_button` (`style`, `icon`, `size`, `icon_only`, `label`, `class`, `mode`, `modal_size`, `destinations`). The share sheet uses `FlatPack::Modal` at `sm` unless `modal_size` overrides it. A per-call argument still wins. `mode: :copy` stays the default, so existing calls keep the plain copy button. The copied string is Flatpack's clipboard "Copied" text. Publishable does not depend on Shareable.

## [0.13.3] - 2026-11-11

### Fixed
- API and MCP `publish`, `unpublish`, and `update_publishable` write as `access_grant.actor` (the Accessible actor on the grant). Host `authorize_write` policies that check that actor see the person with edit access, not the API client credential. A write `authorize_write` denies still surfaces as `InvalidActionInputError`, the same as other Update/Transition service failures. Recording Studio API rejects a token whose grant has no actor before the handler runs.

### Upgrade Notes
- Install Publishable `0.13.3`. No migration.
- OAuth user tokens that already had edit access can publish and unpublish when `config.authorize_write` calls Accessible on the write actor. Tokens whose grant actor has no edit access are still denied.

## [0.13.2] - 2026-11-06

### Security
- Lockfiles resolve Rails 8.1.4.1, rack 3.2.8, nokogiri 1.19.7, loofah 2.25.3, rails-html-sanitizer 1.7.2, and dummy net-ssh 7.3.8.

## [0.13.1] - 2026-11-02

### Changed
- Social and SEO title fields use Flatpack `TextInput` `character_count:` and `max_characters:`. The hand-rolled title counter markup, data attributes, and inline counter script are gone. `maxlength` stays on those inputs as the hard limit.
- Title counter copy is Flatpack's English `text.characters_with_limit` (`%{count}/%{limit} characters`). Hosts that need another language add that Flatpack key themselves.

### Notes
- `form.character_count` remains in the English copy table and dummy French locale. Nothing reads it.

### Upgrade Notes
- Install Publishable `0.13.1`. No migration.
- Reload Flatpack CSS and JavaScript so `TextInput` counters update as people type.
- Hosts that overrode the social or SEO templates should drop the custom title counter and pass `character_count: true` plus `max_characters:` (70 on social, 60 on SEO). Keep `maxlength:` if the hard limit should stay.
- `form.character_count` is unused. It is still shipped so removing it stays a later public i18n change.

## [0.13.0] - 2026-10-30

### Changed
- Quick actions use Flatpack 0.1.331 Dropdown hooks. The control is a kit `FlatPack::Button::Dropdown::Component`. It no longer subclasses Dropdown to override `menu_classes`, `menu_attributes`, or the trigger markup. Host classes still go on the trigger. `menu_class:` and the `publishable-quick-actions-menu` hook go through `menu_class:`. The menu id goes through `menu_attributes:`. The live label is `with_trigger_label`. Publish and unpublish forms set `data-flat-pack-dropdown-keep-open`.
- The gemspec requires `flat_pack` `>= 0.1.331`. Development and dummy pin Flatpack `v0.1.331`.

### Upgrade Notes
- Install Publishable `0.13.0`. No migration. Flatpack must be `0.1.331` or newer.
- Reload Flatpack CSS and JavaScript. Rebuild host Tailwind so `ms-auto` exists if the host did not already use it.
- Stop subclassing Dropdown to override `menu_classes`, `menu_attributes`, or the trigger button. Pass `menu_class:` and `menu_attributes:`. Swap trigger copy with `with_trigger_label`. Put extra rows in `menu_html`. A form in that HTML needs `data-flat-pack-dropdown-keep-open` or the menu closes. `menu_form` is for a field panel, not these action rows.

## [0.12.2] - 2026-10-28

### Changed
- Copilot and rails-architect agent notes name this gem instead of the original template.

### Removed
- Tracked SimpleCov output under `coverage/` and `test/dummy/coverage/`. Both directories are gitignored.
- Leftover `docs/gem_template/` notes. The README no longer points at that folder.
- Unused nested dummy workflow at `test/dummy/.github/workflows/ci.yml`.
- Stale `UPDATE_SUMMARY.md` and `MIGRATION_NOTES.md`.

### Upgrade Notes
- Install Publishable `0.12.2`. No migration. Hosts do not need a code change.

## [0.12.1] - 2026-10-28

### Changed
- Development and dummy pin Flatpack `v0.1.329`, Root Switchable `v0.11.0`, dummy Admin `v2.5.1`, Accessible `v0.21.0`, Cache `v0.5.1`, Metrics `v0.6.1`, and Trashable `v0.11.3`. The dummy no longer prepends PageNav or Card keyword shims. Dummy Root Switchable `config.layout` is `nil` (Recording Studio default layout), not the old `:application_layout` symbol. This alignment is development and dummy only; gemspec floors are unchanged.

### Upgrade Notes
- Install Publishable `0.12.1`. No migration.
- Dummy-only. The gemspec still requires Flatpack `>= 0.1.315`. This gem does not pass `style:` to Card or the old PageNav keywords. Development and dummy sibling pins are aligned to the same wave as other Recording Studio addons (Accessible `v0.21.0`, Cache `v0.5.1`, Metrics `v0.6.1`, Trashable `v0.11.3`).
- Hosts still on Root Switchable 0.9.0 or Admin 2.3.0 with Flatpack 0.1.319 or newer should upgrade those gems (Root Switchable 0.11.0, Admin 2.5.1). Do not shim PageNav or Card. Root Switchable 0.10.0 still calls Dropdown `button_attributes`, which Flatpack 0.1.329 removed.

## [0.12.0] - 2026-10-26

### Changed
- `config.layout` defaults to `nil`. Assignments go through `RecordingStudio::Layout.accept`. `nil` uses `RecordingStudio.configuration.layout`, then `recording_studio/default_layout`. `false` renders no layout. A callable is invoked as `call(controller:)`.
- Gem controllers call `recording_studio_layout`. They no longer set `layout` to a layout name.
- Publish hub, job, and success screens set `content_for :title` and `content_for :subtitle`, and call `flat_pack_page_nav` for back and close. The default layout draws the single page title.
- The publish hub list sits in a Flatpack card with `border: :default`. The rounded theme's own card border width is 0, so the default border is the 1px rule. The card body has no extra padding, so the list dividers meet that border.
- The gemspec requires `recording_studio` `~> 6.1`, `>= 6.1.0`, `flat_pack` `>= 0.1.315`, and `view_component` `>= 4.14`, `< 5`. Development and dummy Gemfiles pin Recording Studio `v6.1.0`, Flatpack commit `1fcbafe94f8eb118f0a22182f63f5110fcc97a56` (`0.1.319`), and ViewComponent `4.19.0`.
- Public pages set `content_for :document_title` from `publishable_document_title` (the SEO title when one is set). `content_for :title` stays the visible heading. The dummy layout and `recording_studio_publishable/application` read `:document_title` for the `<title>` element. Recording Studio's own default layout still uses `:title` for both.

### Removed
- `recording_studio_page_nav` and the empty `:page_nav_right` placeholder on publish screens.
- The dummy no longer includes `RecordingStudio::UsesDefaultLayout` or hard-codes `layout "recording_studio/default_layout"`.

### Upgrade Notes
- Install Publishable `0.12.0`. No migration.
- Recording Studio must be `6.1.0` or newer. Flatpack must be `0.1.315` or newer. ViewComponent must be `4.14` or newer and below `5`.
- Leave `config.layout` nil unless a host layout should replace the Recording Studio layout. `recording_studio_publishable/application` is a bare document. It draws a `<title>` and no page heading, back control, or page nav. Publish screens no longer draw those themselves.
- A host layout that replaces `recording_studio/default_layout` has to render `:title`, `:subtitle`, `flat_pack_page_nav_tag`, and `page_nav_button_group`. Read `:document_title` for the `<title>` element when it should differ from the heading. See Recording Studio's default layout doc.
- Current releases of Accessible, Attachable, Cache, Metrics, Root Switchable, Trashable, API, Admin, and Internationalization still require `recording_studio` below 5. Bundler will not install Publishable 0.12.0 beside those releases. This repository widens that requirement while loading gemspecs. A host that needs both has to do the same until those gems allow 6.1.
- Quick actions call Flatpack 0.1.319's trigger-button API and fall back to `Dropdown#button_attributes` on 0.1.315.
- Root Switchable 0.9.0 still passes PageNav and Card keywords that Flatpack 0.1.319 rejects. The dummy patches those constructors so the host boots. A host that mounts that Root Switchable release with this Flatpack needs the same patch, or a newer Root Switchable.
- Publish screens hide the host's right-hand nav when `publishable_hides_page_nav_right?` is true. Check that helper. The gem no longer writes a placeholder into `:page_nav_right`.
- The dummy language selector uses that same helper. Home and placements keep it. Publish, success, preview, and public screens do not. A session locale still translates those screens.
- Rebuild host Tailwind after the Flatpack bump.

## [0.11.0] - 2026-10-22

### Changed
- `QuickActions::ListComponent` renders its rows inside `FlatPack::Menu::Collapse::Component`. The header is the current state and that state's icon. The old status line and the divider under it are gone. The dropdown variant is unchanged.
- The gemspec requires `flat_pack` `>= 0.1.302`. Development and dummy Gemfiles pin Flatpack `v0.1.302`.

### Upgrade Notes
- Install Publishable `0.11.0`. No migration.
- Flatpack must be `0.1.302` or newer. Reload Flatpack CSS and JavaScript. This Flatpack release does not need a Tailwind rebuild.
- A host dropdown that renders the list now shows one collapsed line. Open it for the publish rows.
- Turbo still updates every quick-actions control for that recording through the shared classes. The list stream updates `publishable-quick-actions-list`, and that node is the whole collapse, so the header shows the new state. The alert stream still updates `publishable-quick-actions-alert` and stays outside the collapse.

## [0.10.0] - 2026-10-22

### Added
- `QuickActions::ListComponent` renders the publish rows for use inside a host dropdown. `render_publishable_quick_actions_list` and `publishable_quick_actions_list_for` render it. `publishable_quick_actions_for` returns the dropdown component so a host layout can pass it to `register_page_nav`.
- `name:` keeps wrapper ids unique when one page shows the control more than once.
- The dummy page `/publishable/placements` shows the dropdown on the page and the rows inside a host dropdown.

### Changed
- Publish and unpublish submit a PATCH form. The outer wrapper stays put. Turbo replaces the label and updates the rows in every quick-actions control for that recording.
- Development and dummy Gemfiles pin Flatpack `v0.1.296`. Card `style:` is gone in that release, and PageNav back and close are slots (`with_back`, `with_close`).

### Upgrade Notes
- Install Publishable `0.10.0`. No migration.
- Rebuild host Tailwind after the Flatpack bump.
- The gem does not call `register_page_nav`. A host that wants the control in the page nav bar registers it from the layout. See the README.
- Inline publish no longer replaces `#publishable_quick_actions_<id>`. The node stays. Turbo `targets` updates every quick-actions control for that recording through the shared classes `publishable-quick-actions-for-<recording id>` plus `publishable-quick-actions-state`, `publishable-quick-actions-menu-items`, `publishable-quick-actions-alert`, or `publishable-quick-actions-list`. The submitting control's size, name, and state overrides are what the other controls pick up.

## [0.9.2] - 2026-10-20

### Fixed
- Concurrent child-per-parent unique index swap so publishable index migrations are safe on live tables (#34).

## [0.9.1] - 2026-10-19

### Fixed
- The unique partial index `index_rs_publishable_child_per_parent` on the shared `recording_studio_recordings` table is created with `CONCURRENTLY` in its own migration. The publishables table migration stays transactional.
- `20260516000100` skips `index_publishables_on_status_and_publish_times` when a valid plain btree index on `status`, `publish_at`, and `unpublish_at` already exists. Expression indexes are ignored.
- Hosts that already created that duplicate get a migration that drops it concurrently when `index_rs_publishables_on_state_window` is that same plain index and is valid. That original index is not dropped.
- Copied migrations get distinct versions, in gem order, past the newest host migration. A same-second stamp no longer raises `DuplicateMigrationVersionError`.

### Upgrade Notes
- Install Publishable `0.9.1`.
- Run `bin/rails generate recording_studio_publishable:migrations`, then `bin/rails db:migrate` on a direct database connection. PgBouncer transaction pooling cannot run these migrations.
- Safe on a live `recording_studio_recordings` table. Concurrent statements set `lock_timeout` and `statement_timeout` to 0 so they can wait for an older transaction, then restore the previous values. Check `pg_stat_activity` for an idle transaction first. Steps are in `UPGRADING.md`.
- A unique index built before `trashed_at` existed is swapped in place: build `_new`, drop the old index, then rename. `_new` is reused only when it matches that unique index. If `_new` is INVALID it is dropped and the old index stays. A cancelled drop can be finished by migrating again.
- If this run leaves `index_rs_publishable_child_per_parent` INVALID, the migration drops that invalid index and stops. An INVALID unique index left by an earlier attempt is not dropped. Rebuild steps are in `UPGRADING.md`.

## [0.9.0] - 2026-10-15

### Added
- Hosts can style the publish quick-actions dropdown without a view override. `class:` merges onto the trigger, other HTML attributes land on that button, and `menu_class:` stays with the menu after FlatPack moves it to `document.body`.
- `states:` and `config.quick_actions_states` override `style`, `icon`, `icon_variant` (`:outline`, `:solid`, `:mini`, `:micro`), and `icon_style` (`:primary`, `:success`, `:warning`, `:danger`) for draft, scheduled, and published. A partial entry keeps the other defaults. A per-render value wins over config. `render_publishable_quick_actions` forwards these options. Inline publish and unpublish keep the per-render class, menu class, and states.
- `EditButtonComponent` merges a host `class:`. Config defaults are `quick_actions_button_class`, `quick_actions_menu_class`, and `quick_actions_states`.

### Changed
- Published quick actions use the default button style with a solid `check-circle` icon coloured success, so only the icon is green. Draft and scheduled are unchanged.
- Dummy and development Gemfiles pin Flatpack `v0.1.243`. Card `style: :outlined` is gone in that release, so the summary card and dummy docs cards use `border: :strong`.

### Upgrade Notes
- Install Publishable `0.9.0`. No migration.
- Rebuild host Tailwind after the FlatPack bump so the icon colour utilities are generated.
- Published no longer uses the success button style. Set `states: { published: { style: :success } }` to paint the whole button green again.

## [0.8.0] - 2026-10-12

### Added
- `Copy::ENGLISH` supplies an English `default:` on every `Copy.t` lookup under `recording_studio.publishable.*`, so a host locale without a fallback never shows "translation missing".
- Boot-order host override under `test/dummy/config/locales/recording_studio_publishable_host.en.yml` for the rarely shown `errors.unknown_transition` key, with a real transition-flash assertion.
- Validation i18n tests cover English `errors.details` fidelity and host-override / non-English full_messages for the existing string-typed `unpublish_at` window error (behavior unchanged from main).

### Changed
- `locales_test` load-path check now asserts the gem `en.yml` file actually drives lookups (and that the engine exposes that path), instead of only checking a path setup already injected.

### Upgrade Notes
- Install Publishable `0.8.0`. No migration.
- No host code change is required for English.

## [0.7.0] - 2026-10-10

### Added
- After-commit `ActiveSupport::Notifications` for public visibility: `published.recording_studio_publishable`, `unpublished.recording_studio_publishable`, and `revised.recording_studio_publishable` when a live publication’s snapshot fields change.
- `RecordingStudioPublishable.subscribe(:published) { |event| ... }` wraps those event names.
- `WindowTransitionJob` emits the same published/unpublished events when a stored `publish_at` or `unpublish_at` window becomes due. Visibility itself stays a time-based read; the job is the write-adjacent signal.

### Upgrade Notes
- Install Publishable `0.7.0`. No migration.
- Subscribe from other gems (Downloadable, Presskits, webhooks) with `RecordingStudioPublishable.subscribe` or `ActiveSupport::Notifications.subscribe`. Publishable does not know about those gems.
- Events fire after commit. Payload keys: `recording_id`, `recordable_type`, `recordable_id`, `publishable_recording_id`, `publishable_id`, `previous_publishable_id`, `actor_type`, `actor_id`, `previous_state`, `current_state`, `occurred_at`, `source`.
- Configure Active Job with an adapter that honors `wait_until` so scheduled go-live and expiry notify. Queries (`published`, `currently_published?`) do not wait for the job.
- Trash and parent-content revises are not Publishable visibility writes. They do not emit these events.

## [0.6.0] - 2026-10-09

### Added
- Engine public fallback (`published/show`) and staff summary card copy use Rails I18n under `recording_studio.publishable.published.*` and `recording_studio.publishable.summary.*`.
- Dummy integration test loads a test-only English override from `test/dummy/test/locales/` last on `I18n.load_path` for one request, asserts the host string on a real page, then restores `I18n.load_path` so the default dummy UI stays gem English.

### Changed
- Engine layout title and `application-name` meta pass an English `default:` so non-HTML surfaces never emit "Translation missing".

### Upgrade Notes
- Install Publishable `0.6.0`. No migration.
- No host code change is required for English. To translate or override the new keys, define the same `recording_studio.publishable.summary.*` and `recording_studio.publishable.published.*` keys in the host's own `config/locales`.
- Do not add an explicit `i18n.load_path` initializer for this gem.

## [0.5.0] - 2026-10-08

### Added
- Customer publish-flow copy uses Rails I18n under `recording_studio.publishable.*`. The gem ships English only in `config/locales/en.yml`.

### Changed
- Dummy pins FlatPack `v0.1.209` and Admin `v2.0.7`, and adds Recording Studio Internationalization (dummy only) with a French locale file covering every engine key.

### Upgrade Notes
- Install Publishable `0.5.0`. No migration.
- Copy `recording_studio.publishable.*` into host locale files for other languages.
- Arguments and config that override copy still win over locale defaults. Stored titles, slugs, SEO, and social fields stay data.
- Do not add `RecordingStudio_Internationalization` as a gemspec dependency. Add it on the host if you want a language selector.

## [0.4.0] - 2026-10-01

### Added
- Optional Recording Studio API member actions on the parent recording: `publish`, `unpublish`, and `update_publishable`. The addon registers them only when `recording_studio_api` is installed. Hosts opt in by listing those names in `capability_actions`. State changes still go through the existing publishable services. The response is the parent recording plus its publishable fields.

### Upgrade Notes
- Bump to `recording_studio_publishable` `0.4.0`
- No schema change. Apps that do not install `recording_studio_api` keep the same behavior
- Hosts that want the actions pass `capability_actions: %i[publish unpublish update_publishable]` when they register the recordable with Recording Studio API

## [0.3.1] - 2026-09-17

### Changed
- Dummy Pages turn SEO title and description on. The SEO screen for a page now has Title and Description, not only slug
- The SEO form leads with Title, then Slug and Description. Advanced holds noindex and Canonical URL. Advanced starts open when either of those is set
- noindex asks search engines not to index the page. Canonical URL is the preferred URL. Help text explains both in plain language and does not promise search engines will obey

### Upgrade Notes
- Bump to `recording_studio_publishable` `0.3.1`
- Dummy Pages now use `seo: true` (the default). Hosts that still want those search tags off keep `seo: false` on the type
- Hosts that overrode `search.html.erb` should match Title, Description, and Advanced (noindex, Canonical URL) if they want the same layout and copy

## [0.3.0] - 2026-09-16

### Added
- `QuickActions` is a Flatpack status dropdown for host pages. The closed button names Draft, the scheduled date (for example `Jan 22`), or Published. The menu holds `Publish now` (`rocket-launch`), `Schedule` on drafts, `Change schedule` when a date is already set, `Unpublish`, Preview or View, then SEO and Social. Draft uses `pencil-square`
- Draft and scheduled menus open Preview in a new tab at `/recordings/:recording_id/publishable/preview`. That route is for people who can see the page, renders the public template, and sends `noindex,nofollow`. Logged-out visitors get 404. Live menus open View at the public URL
- Inline transitions (`inline=1` or a Turbo Stream request) stay on the host page. Turbo Stream replaces the dropdown. HTML falls back to `redirect_back`
- Publish settings is a hub. Preview or View sits at the top of that list, then Schedule, SEO, and Social. Schedule in the dropdown opens the schedule screen. SEO and Social in the dropdown open those screens
- Inline publish and unpublish replace the dropdown only. They do not insert a success banner next to it
- Inline Turbo replace keeps the host `size` so a small Pages dropdown does not jump to medium after publish

### Changed
- Dummy home uses the dropdown in the Publish column. The dummy article page uses it for signed-in people. Dummy now loads Turbo so those PATCHes stay on the page
- Published uses Flatpack success style and the `check-circle` icon. Dummy Pages puts Page in the page title slot so there is space above the table
- Dummy seeds a scheduled Winter preview page so the three closed states can be shown
- The stuffed accordion publish form is gone. Job forms post back to the same update path with a `section` and return to that screen
- Search fields are Title in search and Description in search. The job is labeled SEO. Canonical URL and Search listing stay on that screen even when SEO tags are off
- Dummy Pages uses a plus icon with the label Page. The Pages table column for listing is SEO
- Schedule, SEO, Social, and the Publish hub stay left-aligned. Job forms and the hub list use a narrower desktop width. Those screens hide the workspace switcher and Sign out
- Scheduled dropdowns use `Change schedule` and show the date on the closed button. Draft and published menus still say `Schedule`
- The Scheduled trigger uses Flatpack default style, not warning

### Upgrade Notes
- Render `RecordingStudioPublishable::QuickActions::Component` (or `render_publishable_quick_actions`) on host pages where people should see and change publish state
- The component always sends `inline=1`. Those requests no longer open the gem Publish or success screens
- Publish settings opens the hub. That list starts with Preview or View, then Schedule, SEO, and Social. Those jobs open `/recordings/:recording_id/publishable/schedule`, `/search`, and `/social`
- Preview is not a query param on the public URL. People who can see the page can open Preview. Live menus use View. Public templates can render `publishable_preview_badge`
- PATCH without `inline=1` still redirects to the gem screens, as before
- Hosts that overrode `edit.html.erb` as one form should switch to the hub and the job screens
- The Search job is now labeled SEO. The path is still `/publishable/search`
- Bump to `recording_studio_publishable` `0.3.0`

## [0.2.1] - 2026-09-02

Cloud Agent install no longer fails a warm environment rebuild. Skills still
fetch at Build.

### Fixed

- `.cursor/install.sh` skips apt, ruby-build, db:prepare, and tailwind when
  Ruby, bundle, and Postgres are already usable. A skippable provision
  failure no longer fails the Build. Fetch-skills always runs last.

### Added

- Cloud Agent Builds fetch RecordingStudio_cursor_plugin through
  `.cursor/fetch-skills.sh`. The repository tracks `.cursor/environment.json`,
  `.cursor/install.sh`, `.cursor/start.sh`, and `.cursor/fetch-skills.sh`.
  Fetched skills and plugin rules stay gitignored.

### Upgrade Notes

- No host or schema changes. Rebuild the Cloud Agent environment with Draft
  off so Build loads the pack.

## [0.2.0] - 2026-08-21

### Breaking
- Host enablement is only `include RecordingStudio::Capabilities::Publishable.to(**opts)` on opted-in recordables. `RecordingStudioPublishable::ParentRecordable` and `recording_studio_publishable(...)` are removed
- The engine does not include publish helpers on every `RecordingStudio::Recording`. Scopes live on opted-in types only
- Runtime dependency is now RecordingStudio `~> 4.2`
- `config.layout` is the layout setter. `config.default_layout` is removed
- `publishable_head_tags` no longer accepts `title:`
- Path, schedule, and SEO come from `.to` keywords plus `capability_options` / `register_public_renderer`. Class attributes `recording_studio_publishable_path_template`, `_schedule_enabled`, and `_seo_enabled` are removed

### Added
- Canonical `.to` wrapper around core 4.2.0 `RecordingStudio::Capabilities.include_for(:publishable, **options)`
- Capability registration with `child_recordables: ["RecordingStudioPublishable::Publishable"]`
- Soft-detection for optional `trashed_at` so Trashable can stay out of the gemspec DAG
- `publishable_head_tags` now emits `meta name="robots"` from `meta_robots` (default `index,follow`)
- Canonical URL is an optional override on the management screen and Update service. Blank uses the public URL
- `indexable` / `indexable?` on opted-in parent types for public lists and search

### Changed
- Dummy pins Recording Studio `v4.2.0`, Accessible `v0.6.1`, Attachable `0.4.0`, Flatpack `v0.1.133`, and dummy-only Root Switchable `v0.5.0`
- Dummy authenticated layout is Recording Studio's default layout (`UsesDefaultLayout`) with PageNav back + close, workspace switcher, and Sign out. There is no homemade Dummy publishables landing or sidebar
- Dummy layouts set Flatpack's built-in `<html data-theme="rounded">` (not custom CSS). Stylesheets load in kit order (`flat_pack/variables`, `flat_pack/application`, `flat_pack/rich_text`, then Tailwind) so Table and Accordion match https://flatpack.bowerbird.io/
- Dummy Tailwind scans Flatpack components (and a `tmp/tailwind` mirror) so table and accordion utilities such as `w-5` / `h-5` are present. Importmap lazy-loads Flatpack controllers like gem_template v0.2.0
- Publish edit/success use the layout PageNav (`page_nav_anchor_url` mapped to Flatpack `anchor_href`) so there is one close control, not a second PageNav in the gem view
- The publish screen accordion for canonical URL and listing is labeled **Search engines**, not Search. Field copy stays Canonical URL and Search listing
- README now describes Publishable rather than GemTemplate
- `publishable_head_tags` no longer emits `<title>`. Layouts yield `publishable_document_title` so there is one document title

### Upgrade Notes
- Host apps must move to RecordingStudio `~> 4.2` with this gem
- Replace `include RecordingStudioPublishable::ParentRecordable` and `recording_studio_publishable(...)` with `include RecordingStudio::Capabilities::Publishable.to(**opts)`. There is no alias
- Use `config.layout`. Do not set `config.default_layout`
- Stop passing `title:` to `publishable_head_tags`. Yield `publishable_document_title` from the layout or public view
- Do not read `recording_studio_publishable_path_template`, `recording_studio_publishable_schedule_enabled`, or `recording_studio_publishable_seo_enabled` from the model. Use `.to` keywords, `RecordingStudio.capability_options(:publishable, for: Type)`, and `configuration.public_path_for`
- Do not add `recording_studio_trashable` unless the host actually uses trash. Publish queries skip `trashed_at` when the column is absent
- Run `bin/rails generate recording_studio_publishable:migrations` and `bin/rails db:migrate` so the unique publishable-child index is created without assuming `trashed_at`
- Use `Page.indexable` / `page.indexable?` for public lists and search. Do not invent a parallel indexable helper
- Canonical URL and search listing are on the publish management screen (Search engines accordion) and the Update service. Blank canonical uses the public URL. If you overrode the edit view and still label that accordion Search, rename it to Search engines

## [0.1.2] - 2026-06-05

### Changed
- Updated RecordingStudio integration to strict declaration mode in the dummy app and aligned addon dependency locks.
- Added optional Active Storage service switching via `ACTIVE_STORAGE_SERVICE` for development/production, with S3 smoke-test support in dummy app dependencies.

### Changed
- Bumped the dummy app FlatPack dependency from `v0.1.33` to `v0.1.74` and pinned it by tag in `test/dummy/Gemfile`

## [0.1.1] - 2026-04-28

### Changed
- Bumped the dummy app FlatPack dependency from `0.1.2` to `0.1.33` and pinned it by tag in `test/dummy/Gemfile`

## [0.1.0] - 2025-12-04

### Added
- Initial release
- Rails mountable engine structure
- PostgreSQL with UUID primary keys support
- TailwindCSS v4 integration
- GitHub Codespaces devcontainer configuration
- Docker Compose setup with PostgreSQL and Redis
- Install generator for host applications
- Comprehensive README and documentation
- Basic test suite with Minitest

[Unreleased]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.5.0...HEAD
[1.5.0]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.3.2...v1.4.0
[1.3.2]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v1.3.1...v1.3.2
[0.13.2]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v0.13.1...v0.13.2
[0.13.1]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v0.13.0...v0.13.1
[0.13.0]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v0.12.2...v0.13.0
[0.12.2]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v0.12.1...v0.12.2
[0.12.1]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v0.12.0...v0.12.1
[0.12.0]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v0.11.0...v0.12.0
[0.9.0]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v0.8.3...v0.9.0
[0.8.0]: https://github.com/bowerbird-app/recording_studio_publishable/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.7.0
[0.6.0]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.6.0
[0.5.0]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.5.0
[0.4.4]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.4.4
[0.4.3]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.4.3
[0.4.2]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.4.2
[0.4.1]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.4.1
[0.4.0]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.4.0
[0.3.1]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.3.1
[0.3.0]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.3.0
[0.2.1]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.2.1
[0.2.0]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.2.0
[0.1.2]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.1.2
[0.1.1]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.1.1
[0.1.0]: https://github.com/bowerbird-app/recording_studio_publishable/releases/tag/v0.1.0
