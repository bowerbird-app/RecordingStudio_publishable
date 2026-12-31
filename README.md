# Recording Studio Publishable

Recording Studio Publishable is the opt-in publish-state addon for `RecordingStudio`.

A parent recordable type such as a page or article can hold one child publishable recording. That child stores slug, schedule, SEO, and social card state. Installing the gem does not enable publish behavior on every recordable.

## What the gem provides

- gem name: `recording_studio_publishable`
- Ruby namespace: `RecordingStudioPublishable`
- capability opt-in through `RecordingStudio::Capabilities::Publishable.to`
- a child `RecordingStudioPublishable::Publishable` recordable that holds publish state
- scopes on opted-in parent types: `published`, `scheduled`, `draft`, `unpublished`, plus window filters
- recording helpers such as `publishable_child_recording`, `current_publishable`, and `publishable_public_path`
- `publishable_share_button` for copying the absolute public page URL of a live recording
- public routing and Flatpack management screens for the current publishable child

Trashable is optional. Publishable does not depend on it. Publish queries use `RecordingStudio::Recording.kept` and `RecordingStudio.kept_sql`. Those match every recording until a host addon registers a kept filter.

## Installation

Requires PostgreSQL 16+.

Add the gems to your host app. This addon requires Recording Studio 7.0 or newer (below 8), Recording Studio API 0.24 or newer (below 1), Flatpack 0.2.27 or newer, and ViewComponent 4.14 or newer (below 5):

```ruby
gem "recording_studio"
gem "recording_studio_publishable"
```

Then run:

```bash
bundle install
bin/rails generate recording_studio_publishable:install
bin/rails generate recording_studio_publishable:migrations
bin/rails generate recording_studio:single_child_index
bin/rails db:migrate
```

Upgrades: copy the migrations again, generate `recording_studio:single_child_index`, then `bin/rails db:migrate` on a direct database connection. PgBouncer in transaction pooling mode cannot run the index drop: it turns the DDL transaction off, Rails holds a session advisory lock, and `SET lock_timeout` and `SET statement_timeout` have to stay on that same session. Check `pg_stat_activity` for an idle transaction before you migrate, or the deploy waits for it. `DropPublishableChildPerParentIndex` drops `index_rs_publishable_child_per_parent` with `CONCURRENTLY`, including an `INVALID` copy. Core's generator adds `index_recording_studio_recordings_on_single_child`. Keep that index only. It counts trashed rows. A duplicate status index is still dropped only when `index_rs_publishables_on_state_window` is a matching valid index. Steps and the duplicate check are in `UPGRADING.md`.

## Setup

Mount the engine if you did not use the install generator:

```ruby
mount RecordingStudioPublishable::Engine, at: "/"
```

Configure RecordingStudio normally, then enable Publishable only on the types that should have public publish state:

```ruby
RecordingStudio.configure do |config|
  config.recordable_types = %w[
    Workspace
    Folder
    Page
    Article
    RecordingStudioPublishable::Publishable
  ]
  config.actor = -> { Current.actor }
end

class Workspace < ApplicationRecord
  recording_studio_recordable label: "Workspace", plural_label: "Workspaces", root: true
end

class Folder < ApplicationRecord
  recording_studio_recordable label: "Folder", root: false, allowed_parent_types: %w[Workspace Folder]
end

class Page < ApplicationRecord
  recording_studio_recordable label: "Page", root: false, allowed_parent_types: %w[Workspace Folder Page]

  include RecordingStudio::Capabilities::Publishable.to(
    public_controller: "pages",
    public_action: :show,
    schedule: true,
    seo: true
  )
end

class Article < ApplicationRecord
  recording_studio_recordable label: "Article", root: false, allowed_parent_types: %w[Workspace Folder Article]

  include RecordingStudio::Capabilities::Publishable.to(
    public_controller: "articles",
    public_action: :show,
    path: "/blogs/:uuid/:slug",
    schedule: true,
    seo: true
  )
end
```

## Adding to a recordable

Recordables stay opt-in. Include the capability only on the models that should publish:

```ruby
class Page < ApplicationRecord
  recording_studio_recordable label: "Page", root: false, allowed_parent_types: %w[Workspace Folder Page]

  include RecordingStudio::Capabilities::Publishable.to(
    public_controller: "pages",
    public_action: :show
  )
end
```

That registers the addon capability on `Page` while leaving other recordables, such as `Folder`, unchanged. Non-publishable types do not receive publish scopes.

`.to` wraps core 4.2.0 `RecordingStudio::Capabilities.include_for(:publishable, **options)`. That include is the host enablement API.

Optional `.to` keywords:

- `path` — public path template. Must include `:uuid`. Defaults to `/published/:uuid/:slug`
- `public_controller` / `public_action` / `public_layout` — how the public route renders the parent
- `schedule` — whether schedule controls are enabled (default `true`)
- `seo` — whether SEO-only tags are enabled (default `true`)
- `toast` — after this type goes live, `true` shows "Published." and a string shows that line. Omit it for no line
- `modal` — `:share` opens the share sheet with the live public URL, or a callable `->(recording) { "/live/#{recording.id}" }` loads that path in a navigable modal. Omit it to open nothing
- `defaults` — title, description, image, and site name for a live page when the saved fields are blank. Each value is a string or `->(recording) { ... }`. The callable receives the parent recording. Omit it and the previous fallbacks stay
- `reload` — `true` reloads the host page after a successful inline publish, unpublish, or modal save. Omit it or pass `false` to keep the Turbo Stream update of the publish control

## Querying published parents

Scopes live on the opted-in recordable class:

```ruby
Page.published.limit(12)
Page.indexable.count
Page.scheduled
Page.draft
Page.unpublished
Page.published_in(2.weeks.ago..Time.current)
page.published?
page.indexable?
page.published_url
RecordingStudio::Recording.currently_published.limit(12)
```

`published`, `indexable`, `scheduled`, `draft`, and `unpublished` use the newest kept parent recording and that parent's kept publishable child. Kept means every registered recording filter passes, including trash once Trashable registers one. A trashed parent, a trashed publishable, or an older parent does not put the recordable on the list. The publish window is `Publishable.currently_published`. `publish_at` at the current time is inside the window. `unpublish_at` at the current time is outside it.

A request that loads several of those recordables, or their parent recordings, shares the follow-up reads. The newest kept parent for the set is one query. The kept publishable children for those parents are one query, and that query includes each publishable row. `published?` for the set is one query. `currently_published?` answers from the loaded publishable row when that row is loaded and every recording filter can be answered in memory. One recordable on its own still reads on each call, so a held object follows publish, unpublish, expiry, and trash. Publish, unpublish, and `reload` drop the shared notes and read again. Nothing is stored in `Rails.cache`.

`first_published_at` is the first time that publishable was live. A save sets it when status is published and the window is open. The stored value is `publish_at` when that time is present and already due, and the current time when `publish_at` is blank. A future `publish_at` leaves `first_published_at` empty. `WindowTransitionJob` sets it to `publish_at` when that time arrives. Unpublish, republish, reschedule, and later edits leave the stored time in place. `update_publishable` and the publish form do not accept this field.

`indexable` is the list Support and Press kits should use for public search. It is the published list, minus robots values that contain `noindex`, minus a canonical URL that is not a path or an http or https URL with a host. A blank canonical stays in the scope. `Page.indexable` does not ask Routing whether the public URL resolves. Call `indexable?` or `indexable_url` on the rows you render. `limit` and `count` run in SQL.

`RecordingStudio::Recording.currently_published` is the same window for one recording and its kept publishable child. It does not require that recording to be the newest parent of the recordable. Chain it with other recording conditions. These scopes do not grant access. Accessible still decides who can read a root.

`publishable_head_tags` emits description, canonical, robots, and social tags for live pages. It does not emit `<title>` and does not take a `title:` argument. Layouts should yield `publishable_document_title` as the single document title. On Preview it emits only `noindex,nofollow`. Both helpers share one tag renderer. The engine includes `publishable_head_tags` and `publishable_document_title` on Action View, so a host view or a mounted engine can call them without including `RecordingStudioPublishable::ApplicationHelper`.

`publishable_head_tags` defaults to `layout_slots: false`. That return value is the full tag set. On Recording Studio's default layout, pass `layout_slots: true` and put the return value in `:head`.

```erb
<% content_for :head do %>
  <%= publishable_head_tags(layout_slots: true) %>
<% end %>
```

That fills `:document_title`, `:seo_description`, `:og_title`, `:og_description`, `:og_type`, and `:og_url` when those slots are empty. The layout writes those tags. The helper returns canonical, robots, `og:image`, `og:image:width`, `og:image:height`, and Twitter tags. A slot the view already set stays as it is. With SEO disabled for the type, `:seo_description` stays empty and canonical is omitted. On Preview, `layout_slots: true` still returns `noindex,nofollow` and fills `:document_title` when the view has not set it.

`seo_head_tags` is the same renderer for a static page that has no publishable record. Host views and mounted engines can call it. The engine includes it on Action View. On Recording Studio's default layout it fills `:document_title`, `:seo_description`, `:og_title`, `:og_description`, `:og_type`, and `:og_url`, then returns only the tags that layout does not already write: canonical, robots, `og:image`, Twitter tags, and optional JSON-LD. Put that return value in `content_for :head` or in `recording_studio/_default_layout_head`.

```erb
<% content_for :head do %>
  <%= seo_head_tags(
        title: "Help",
        description: "Find an answer.",
        canonical_url: "/help",
        social_image_url: "/card.png"
      ) %>
<% end %>
```

A relative `canonical_url`, `public_url`, or `social_image_url` becomes absolute with `request.base_url`. `og_type` defaults to `"website"`. `robots` defaults to `index,follow`. Pass `robots: false` to omit the robots tag. `site_name` falls back to `config.site_name`. `social_image_url` falls back to `config.default_social_image`. `json_ld` accepts a Hash, an Array of Hashes, or a JSON string and is escaped so `</script>` cannot leave the tag.

Pass `layout_slots: false` or `standalone: true` to `seo_head_tags` on a page that does not use the default layout. That return value is the full tag set, including description and Open Graph tags.

```erb
<%= seo_head_tags(
      title: "Help",
      description: "Find an answer.",
      canonical_url: help_url,
      layout_slots: false
    ) %>
```

`publishable_document_title` uses `seo_title`, then the per-type default title, then the recordable title, then `social_title`, then "Published page".

A recordable can define `publishable_description`. Return a plain string, or nil when that recordable has nothing to add. Leave the method off and Publishable does not guess which field holds the body. The gem reads it with `try`. It removes `script` and `style` text, strips the remaining HTML tags, squishes whitespace, and truncates the text on a word boundary. A blank result is omitted. A raised error is treated as nil. Preview, draft, scheduled, and unpublished pages return before the gem calls the method.

The meta description is emitted only when SEO is enabled for that type. The order is the `description:` argument, then `seo_description`, then the per-type default description, then `publishable_description`. Default text and `publishable_description` are sanitized and truncated to 160 characters.

`og:title` and `twitter:title` use the `social_title:` argument, then `social_title`, then `seo_title`, then the per-type default title, then the recordable title, then "Published page".

`og:description` and `twitter:description` use the `social_description:` argument, then `social_description`, then `seo_description`, then the per-type default description, then `publishable_description`. That fallback text is sanitized and truncated to 200 characters. `SharePreview` uses the same social title, description, and image order. It has no keyword argument, so it starts at the saved social fields.

`og:image` and `twitter:image` use the `social_image_url:` argument, then the attached social image, then the per-type default image, then `config.default_social_image`. An attached image is 1200 by 630. A default URL does not add width or height. With an image, the Twitter card is `summary_large_image`. With none, it is `summary`.

`og:site_name` uses the per-type site name, then `config.site_name`. A blank value is omitted.

Default strings and callables are read only while the recording is live. A draft, a scheduled page, and an unpublished page do not call them and do not emit them. A saved field wins. Clearing that field uses the default again. `config.site_name` is a string. `config.default_social_image` is a URL or a callable with the same recording argument. Both default to nil.

The dummy `Article` sets `defaults`. A live article with blank SEO fields uses "Title | Notes", the excerpt, `/icon.png`, and the site name "Notes". Pages with no per-type defaults use `config.site_name` ("Studio") and `config.default_social_image`.

The dummy `Article` returns `excerpt`.

```ruby
def publishable_description
  excerpt
end
```

Canonical URL is an optional override on the SEO screen, under Advanced. Leave it blank to use the public URL. Fill it only when another address should be the preferred URL. noindex is on that same Advanced panel. It asks search engines not to index the page. The page stays live. The SEO screen and the Update service both accept those fields, including when SEO tags are turned off for that type.

SEO title is capped at 60 characters and social title at 70. Both fields use Flatpack `TextInput` with a live character count and `maxlength` as the hard stop. The description fields already counted that way. Counter copy is Flatpack English (`12/60 characters`). Hosts add the Flatpack locale key if they need another language.

Recording instance helpers work on the parent recording after the capability is enabled:

```ruby
page_recording.current_publishable
page_recording.publishable_child_recording
page_recording.currently_published?
page_recording.publishable_public_path
page_recording.publishable_public_read
```

`publishable_public_read` is the public read for one recording. `PublishableSnapshot` uses it for `publish`, `unpublish`, and `update_publishable`. Press kits and press centers can merge the same hash into show and list payloads.

The hash has `status`, `slug`, `publish_at`, `unpublish_at`, `first_published_at`, `public_path`, and `public_url`. `status` is `draft`, `published`, or `scheduled`. `publish_at`, `unpublish_at`, and `first_published_at` are ISO 8601 strings, or empty. `first_published_at` is empty until the recording has been live. `public_path` is the public page path when the recording is live. The path uses the publishable child recording id and the slug. The default template is `/published/:uuid/:slug`. A type that set `path:` uses that template instead.

`public_url` is that path as an absolute URL when `Rails.application.routes.default_url_options` has a host. When that host is missing, `public_url` is empty. `public_path` and `public_url` are both empty unless the recording is live. A draft, a future `publish_at`, an `unpublish_at` that has arrived (including a time equal to now), and a trashed parent or publishable child leave both empty. `publish_at` equal to now is live.

Set the host on `Rails.application.routes.default_url_options`, for example `{ host: "press.example.com", protocol: "https" }`. Mailer `default_url_options` is a separate setting. Outside a request, `Routing` builds an absolute URL from that routes host.

```ruby
page_recording.publishable_public_read
# status, slug, publish_at, unpublish_at, first_published_at, public_path, public_url
```

## Layout

`config.layout` defaults to `nil`. Controllers call `recording_studio_layout` and use the first value that is not `nil`:

1. `RecordingStudioPublishable.configuration.layout`
2. `RecordingStudio.configuration.layout`
3. `"recording_studio/default_layout"`

`false` renders no layout and does not fall through. A callable is invoked as `call(controller:)` and must return a String, `nil`, or `false`. A blank string, a positional callable, or any other value raises `ArgumentError`.

```ruby
RecordingStudioPublishable.configure do |config|
  config.layout = "application"
end
```

`recording_studio_publishable/application` is a bare document. It does not draw the heading or the page nav. Leave `config.layout` nil so the Recording Studio layout draws them.

Per-type `public_layout` (from `Publishable.to` or `register_public_renderer`) is the layout for the public page and for preview. `nil` uses the chain above. `false` renders no layout.

Public pages and preview render HTML. A request for JSON, Turbo Stream, XML, plain text, or another format with no matching template gets 406 Not Acceptable. If the type-specific HTML template is missing, the gem still falls back to `recording_studio_publishable/published/show`. A missing HTML fallback still raises.

A missing or unpublished public HTML URL returns 404 and renders `FlatPack::EmptyState` inside the resolved public layout. The response stays `Cache-Control: private, no-store` and does not print unpublished titles, slugs, or ids. JSON and other non-HTML 404s stay a bare `head :not_found`. Override `recording_studio_publishable/published/not_found` to change the 404 copy. Keep that view on FlatPack components.

Public pages set `content_for :document_title` to the SEO title when one is saved, and `content_for :title` to the visible heading. The dummy layout reads `:document_title` for the `<title>` element. Recording Studio's default layout uses `:title` for both, so a host that does not override that layout shows the heading in the browser tab.

Publish screens set `content_for :title`, `content_for :subtitle`, and `flat_pack_page_nav` for back and close. The default layout draws one `FlatPack::PageTitle`. Do not render a second page title in the view body.

## Host publish control

Put `QuickActions` on a host page to show the current state and change it there. The gem does not register page navigation. Where the control sits is the host's choice.

```erb
<%= render RecordingStudioPublishable::QuickActions::Component.new(recording: page_recording) %>
<%= render_publishable_quick_actions(page_recording) %>
```

The closed button names Draft, the scheduled date (for example `Jan 22`), or Published. Draft is secondary with a pencil icon. Scheduled is the default button style with a clock icon. Published is the default button style with a solid `check-circle` icon coloured success, so only the icon is green. The menu holds the other verbs (`Publish now`, `Schedule` on drafts, `Change schedule` when a date is already set, `Unpublish`), then Preview or View, then SEO and Social.

Publish and unpublish submit a real form (`button_to`, PATCH). Schedule, Preview, View, SEO, and Social are links. A surrounding menu that closes on `a[href]` stays open for the form, and the request is a PATCH rather than a link with `data-turbo-method`.

The outer wrapper stays in the document. Turbo updates the label and the rows in every quick-actions control for that recording, whatever its name or placement. On the list, that update redraws the collapsed line, so the header shows the new state. A failed publish or unpublish appends a Flatpack toast with the error. A warning after a save that worked uses the same toast region. Pass `name:` when one page shows the control more than once. The name is a short slug (`standalone`, `menu`) and becomes part of the wrapper id.

Pass `reload: true` when the rest of the host page must catch up after publish, unpublish, or a schedule modal save. That control then reloads the page instead of only redrawing the button. `reload: false` keeps the Turbo Stream update even when the type set `reload: true`. A denial still toasts and does not reload. After a reload that made the page live, the after-publish toast or modal still runs.

```erb
<%= render RecordingStudioPublishable::QuickActions::Component.new(recording: page_recording, reload: true) %>
```

```erb
<%= render RecordingStudioPublishable::QuickActions::Component.new(recording: page_recording, name: "standalone") %>
```

### In the page nav

Register the dropdown from the host layout, before the layout renders page nav. The host draws that component in the bar.

```erb
<% register_page_nav component: publishable_quick_actions_for(page_recording, name: "page-nav", size: :sm), role: :secondary %>
```

`publishable_quick_actions_for` returns the component. `render_publishable_quick_actions` renders it immediately, which is too early for `register_page_nav`.

A host button group with `collapse: :menu` asks the control for `menu_row`. The phone menu gets the collapsed publish line. Schedule, SEO, and Social on that line open the same modals as the wide dropdown. Publish still submits from the phone line. The wide row keeps the dropdown.

### Inside a host dropdown

`ListComponent` is the publish rows without a second dropdown. Put it inside a host dropdown, next to the host's own items. It is one collapsed line. The line shows the same label as the dropdown button (Draft, the scheduled date, or Published) and that state's icon. Open it for the rows.

```erb
<%= render RecordingStudioPublishable::QuickActions::ListComponent.new(recording: page_recording, name: "menu") %>
<%= render_publishable_quick_actions_list(page_recording, name: "menu") %>
```

Put the list in the host dropdown with `menu_html`. Host verbs use `menu_item`. Do not subclass Dropdown to override `menu_classes` or `menu_attributes`. Pass `menu_class:` and `menu_attributes:` when the menu needs extra classes or an id. Publish and unpublish forms set `data-flat-pack-dropdown-keep-open` so the menu stays open.

```erb
<%= render FlatPack::Button::Dropdown::Component.new(text: "Menu", style: :secondary) do |dropdown| %>
  <% dropdown.menu_item(text: "Rename", icon: "pencil", type: "button") %>
  <% dropdown.menu_html(render(publishable_quick_actions_list_for(page_recording, name: "menu"))) %>
<% end %>
```

The dummy page at `/publishable/placements` shows the dropdown on the page and, inside a host dropdown named Menu, the same rows behind that collapsed line.

### Styling the dropdown

Pass host classes and HTML attributes straight to the component. `class:` merges onto the trigger and does not replace the FlatPack button classes. Other attributes (`data`, `aria`, `title`, `id`) land on that same button. `menu_class:` merges onto the menu. FlatPack moves the open menu to `document.body`, and the class goes with it. The menu also always has `publishable-quick-actions-menu`, so a stylesheet can target the open menu without a per-render class. The wrapper has `publishable-quick-actions`.

`states:` overrides the trigger for `draft`, `scheduled`, and `published`. Each entry accepts `style`, `icon`, `icon_variant`, and `icon_style`. A partial entry keeps the other defaults. Styles are FlatPack button styles (`:default`, `:primary`, `:secondary`, `:ghost`, `:success`, `:warning`, `:danger`, or a style registered with FlatPack). Icons are Heroicon names. `icon_variant` is `:outline`, `:solid`, `:mini`, or `:micro`. `icon_style` is `:primary`, `:success`, `:warning`, or `:danger`, and colours only the icon. Leave `icon_style` unset and the icon inherits the button text colour.

```erb
<%= render RecordingStudioPublishable::QuickActions::Component.new(
  recording: page_recording,
  class: "uppercase tracking-wide",
  menu_class: "ring-2",
  data: { controller: "publish-menu" },
  states: {
    draft: { style: :danger, icon: "bell" },
    published: { icon_variant: :mini, icon_style: :primary }
  }
) %>

<%= render_publishable_quick_actions(page_recording, class: "uppercase", menu_class: "ring-2") %>
```

The same keys are config defaults. Gem screens, including the publish hub and the Turbo update, use them without a view override. A per-render value wins when both are set. Inline publish and unpublish keep the per-render `class:`, `menu_class:`, and `states:` on the next paint. The trigger node keeps its classes. The fresh label carries the style, and a small controller copies that style onto the trigger.

```ruby
RecordingStudioPublishable.configure do |config|
  config.quick_actions_button_class = "uppercase"
  config.quick_actions_menu_class = "ring-2"
  config.quick_actions_states = {
    draft: { style: :danger, icon: "bell" },
    published: { icon_variant: :mini, icon_style: :primary }
  }
end
```

`config.screens_in_modal` defaults to `false`. Schedule, SEO, and Social stay full pages, and the publish control links to them.

Set it to `true` and those three rows open Flatpack navigable modals. The modals render with the publish control, dropdown and list, so the host layout stays as it is. A direct visit to the same URL is still the full page. A save inside the modal closes it, shows "Saved.", and updates the status and the publish control. An invalid save stays in the modal with the error. This needs Flatpack 0.2.27 or later. The schedule screen still reads the browser time zone and the Never placeholder inside the modal.

```ruby
RecordingStudioPublishable.configure do |config|
  config.screens_in_modal = true
end
```

## After a page goes live

`toast` and `modal` on `Publishable.to` run only when this request made the page live. The page was not live, the write committed, and it is live now, not scheduled for later.

A type that sets neither is unchanged. The publish control, the success page, and the API response do not grow a toast or a modal.

```ruby
include RecordingStudio::Capabilities::Publishable.to(
  public_controller: "articles",
  public_action: :show,
  path: "/blogs/:uuid/:slug",
  toast: true,
  modal: ->(recording) { "/live/#{recording.id}" }
)
```

`toast: true` shows "Published." A string is your own line. `modal: :share` opens the share sheet with the public URL filled in. A callable returns one path on your app. That path is loaded in a Flatpack navigable modal, the same way Schedule, SEO, and Social load when `screens_in_modal` is on. Toast and one modal can both be set.

The publish control's Turbo response opens the modal. When a toast and a modal are both set, the toast waits until that modal closes, so the line does not cover the modal. A toast with no modal still shows immediately. A schedule modal save that publishes now closes that screen first, then opens the after-publish modal. The publish line waits for that modal to close. With no toast configured, the screen still closes on "Saved." A full-page publish still redirects to the success page. The modal is on that page, and the toast follows once it closes. Refreshing the success page does not show them again.

Nothing is shown for a draft, an unpublish, a future go-live, an SEO or social edit, a republish of a page that is already live, or a publish the gate denies. A scheduled go-live runs in a job with nobody present, so that job does not toast, open a modal, or call the host callable.

The share URL and the host path are included only when the recording is live. The callable runs only after the gate has allowed the publish and the write has committed. The path has to start with a single `/`. A bad path is dropped and the publish still succeeds.

Your screen should answer the Turbo Frame request. When the frame id is `publishable-after-publish-screen`, render `flat_pack_modal_screen`. Otherwise render the normal page. If the recording is not live, respond with 404 and do not print the public URL.

JSON, the API, and MCP add `just_published`. It is true when that call made the recording live, and false when it did not. Those responses do not include the toast or the modal.

`EditButtonComponent` merges a host `class:` the same way:

```erb
<%= render RecordingStudioPublishable::EditButtonComponent.new(recording: page_recording, class: "uppercase") %>
```

Preview opens in a new tab for a draft or a scheduled page. Live pages use View, which opens the public URL in a new tab. Signed-out visitors get 404.

A recording that already has a publishable child can be previewed by anyone who can view it. A recording with no publishable child renders that same preview page for an owner, an editor, or an admin. A view-only person gets 404. The preview request does not create a publishable child.

Preview sends `noindex,nofollow` and does not emit the live social or canonical tags. Host public templates can render `publishable_preview_badge`.

Publish settings is a hub. The list starts with Preview or View, then Schedule, SEO, and Social. Schedule in the dropdown opens the schedule screen. SEO and Social in the dropdown open those screens.

A change from this control stays on the host page. With Turbo, the wrapper stays and the label and rows update in place, at the size the host rendered. Inline publish and unpublish do not insert a success banner. Without Turbo, the request returns to the same page. Direct PATCHes to the transition route without `inline=1` still use the gem success and edit screens.

## Who can publish

With no checks registered, publish, schedule, and republish work as they do today. A host that wants to limit who can make a page live registers a check on the gate `publishable.publish`. The check runs in the service that writes the change, so the page, the modal, the API, and MCP all get the same answer. It is separate from who can edit. Accessible still decides edit access, and this gate does not replace `authorize_management?`.

The check runs before a new publish, a new or changed go-live time, and a republish. It does not run for unpublish, unschedule, SEO, or social edits. A page that is already live stays live. A denial writes nothing and does not record a publish event.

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

`actor` is the person making the change. `recording` is the parent recording, not the nested snapshot. `status` and `publish_at` are passed as well. Return `true` to allow, `false` to deny with "This can't go live yet.", or `RecordingStudio::GateDecision.deny` to set a reason, a code, and an optional `redirect_to`. A check that raises is denied. `paid?` is the host's method.

On a denial, an HTML page follows `redirect_to` when the check set one. Otherwise the screen renders again with the reason. A modal save returns 422 and shows that text once, in the modal, without a toast. Publish now on the page still toasts. A JSON save from the publish controller returns 403 `{ "error": { "code": "paid_plan", "reason": "..." } }`. The API and MCP return 403 `{ "error": { "code": "forbidden", "message": "..." } }`. `message` is the reason.

The call is `RecordingStudio::GateRun.call("publishable.publish", actor:, recording:, status:, publish_at:)`. Recording Studio 7.8 or later supplies that API.

## Recording Studio API

`recording_studio_api` `>= 1.1`, `< 2.0` is required so per-type OpenAPI copy reaches OpenAPI and the MCP catalog. That release requires Recording Studio `>= 7.1.0`, `< 8.0`. Publishable still only registers the actions when `RecordingStudioApi` is loaded.

Publishable registers capability actions only when `RecordingStudioApi` is available. The actions are `publish`, `unpublish`, and `update_publishable`. Loading this gem does not enable them on a parent type. You opt in with `capability_actions`. The handlers write as `access_grant.actor`, the Accessible actor on the token's grant. Host `authorize_write` policies that check that actor see the person (or client) with the grant. A write that policy denies raises `InvalidActionInputError`. A publish gate denial raises `AuthorizationError`. Recording Studio API renders that as 403 with `error.code` `forbidden` and `error.message` set to the reason. The check receives the same `access_grant.actor` the write uses. For a client-credentials token that actor is the API client, and the user who owns the client is `actor.owner`. Recording Studio API rejects a token whose grant has no actor before the handler runs.

`publish` on an already live parent succeeds and leaves `publish_at` and `unpublish_at` unchanged. `unpublish` on an already draft, unscheduled parent succeeds with no write. It does not create a publishable child when none exists. A scheduled parent still unpublished to draft. `update_publishable` still saves when the payload is empty or unchanged.

Each of those success bodies includes `just_published`. It is true only when that call made the recording live. A republish, a draft, an unpublish, and a future go-live are false. `public_url` is still empty unless the recording is live. A gate denial uses the API error envelope and does not add `just_published`.

`publish`, `unpublish`, and `update_publishable` carry OpenAPI summaries, action descriptions, and (for `update_publishable`) input field descriptions for MCP pages. That wording talks about this recording, not a specific host type. Hosts can still override title, description, and docs-sidebar group (`tag_suffix`) per type with `override_openapi`.

A host can override OpenAPI title, description, and `tag_suffix` for one recordable type without changing other types or the shared `ACTIONS` copy:

```ruby
RecordingStudioPublishable::Api.override_openapi(
  type: "PressKit",
  action: :publish,
  title: "Press Kit - Publish",
  description: "Publishes this press kit so visitors can see the live page.",
  tag_suffix: "Settings"
)
```

`Api.openapi_for(action: :publish, type: "PressKit")` is the merged document for that type. The capability actions pass that lookup to Recording Studio API as `openapi_for:`. The 200 body is still `PublishableSnapshot`.

```ruby
RecordingStudioApi.register_recordable_type_api(
  "PressKit",
  capability_actions: %i[publish unpublish update_publishable]
)
```

`publish` and `unpublish` are POST. Send an empty JSON object.

```http
POST /recording_studio_api/api/v1/press_kits/:id/actions/publish
```

`unpublish` uses that same path, with `unpublish` in place of `publish`.

`update_publishable` is PATCH.

```http
PATCH /recording_studio_api/api/v1/press_kits/:id/actions/update_publishable
```

Named APIs use the other mount shape. The prefix is `/recording_studio_api/apis/:api_key/:api_version`. The resource path after that prefix matches the public API.

The social image id must be an image attachment recording that is a direct child of the publishable child. Create that image through Attachable. Then send its recording id as `social_image_attachment_recording_id`.

`update_publishable` accepts these fields:

- `status`
- `slug`
- `publish_at`
- `unpublish_at`
- `time_zone`
- `seo_title`
- `seo_description`
- `canonical_url`
- `meta_robots`
- `social_title`
- `social_description`
- `social_image_attachment_recording_id`

`status` is `draft`, `published`, or `scheduled`. `scheduled` is stored as `published`. `slug` is cleaned into lowercase URL-safe segments before it is saved. `My Slug` is stored as `my-slug`. A slug is not rejected. Field wording for these inputs lives in `PublishableSnapshot::FIELDS`. `Update` remains the source of truth for schedule and SEO flags. When schedule is off for the parent type, `Update` does not store `publish_at`, `unpublish_at`, or `time_zone`. When SEO is off, `Update` does not store `seo_title` or `seo_description`. `first_published_at` is not an input. The response includes it when the recording has been live.

The 200 body also includes `public_path` and `public_url`. They are output fields. `update_publishable` does not accept them. Both come from `publishable_public_read`. `public_path` is the public page path when the recording is live. `public_url` is the absolute URL when `Rails.application.routes.default_url_options` has a host, and empty when that host is missing. Both are empty unless the recording is live. The `publish` and `update_publishable` descriptions name these fields for MCP and OpenAPI.

## Transition warnings

A type or host gem can attach warning strings to a successful publish transition. Press kits use this when a kit is published while an embargo still hides it.

Register one callback on this gem's configuration. Recording Studio core `before_service` and `after_service` hooks do not carry response warnings. Do not put this callback on those.

```ruby
RecordingStudioPublishable.configure do |config|
  config.warnings_for = lambda do |recording:, action:|
    next [] unless action.to_s == "publish"
    next [] unless recording.recordable_type == "PressKit"
    next [] unless recording.recordable.try(:hidden_during_embargo?)

    ["This kit is hidden until the embargo lifts."]
  end
end
```

Signature. `recording:` is the parent recording (the page, article, or kit). `action:` is a string. API and MCP pass `publish`, `unpublish`, or `update_publishable`. The UI passes the transition name (`publish`, `draft`, `schedule`, `unpublish`).

Return value. Return an array of strings. A single string is wrapped. `nil`, blanks, and a raised error become `[]`.

Call `RecordingStudioPublishable.warnings_for(recording:, action:)` to run the callback. With `config.warnings_for` unset, that method returns `[]`.

Where the strings show up when the array is not empty:

- API and MCP. `PublishableSnapshot` adds a `warnings` key on the 200 body for `publish`, `unpublish`, and `update_publishable`. The key is omitted when the array is empty. Other keys stay the same.
- UI JSON for `#transition`. Same `warnings` key, omitted when empty.
- UI notice after a non-success-page transition. The strings are appended to `Publishable status updated`.
- Inline HTML and turbo-stream success. The strings show as warning alerts. HTML redirect uses `flash[:notice]` only when there is at least one string.
- Published success page. The strings show as warning alerts.

Leave the callback unset and every payload, notice, and redirect stays the same as 1.5.0.

## Lifecycle notifications

Other gems subscribe to publish visibility without Publishable knowing they exist. Do not add a Downloadable or Presskits hook here.

Recording Studio already records snapshot history through `revise` (`action: "updated"` on the publishable child) and can emit `recordings.event_created` for those rows. Core `before_service` and `after_service` hooks run in process for every service, including Update. Register them on `RecordingStudio.configuration.hooks` and check the service class, because that registry sees every gem. Those hooks are not after commit, and they are not "this parent just went live." Use these events instead.

| Event | When |
|---|---|
| `published.recording_studio_publishable` | Public visibility became true |
| `unpublished.recording_studio_publishable` | Public visibility became false |
| `revised.recording_studio_publishable` | A currently live parent got a new publishable snapshot (slug, SEO, social, or schedule fields) |

They fire **after commit**. A rolled-back publish never notifies. No-op writes (unpublish of a draft, live update that does not change publishable fields) emit nothing.

Payload (keyword keys):

- `schema_version` — `1`
- `recording_id` — parent recording (page, article, kit)
- `recordable_type` / `recordable_id`
- `publishable_recording_id` / `publishable_id` / `previous_publishable_id`
- `actor_type` / `actor_id` — present when the write had an actor
- `previous_state` / `current_state` — `status`, `currently_published`, `scheduled`, `publish_at`, `unpublish_at`
- `occurred_at`
- `source` — `"write"` for Update/Transition, `"scheduled"` for a due window

```ruby
RecordingStudioPublishable.subscribe(:published) do |event|
  payload = event.payload
  recording = RecordingStudio::Recording.find(payload[:recording_id])
  # Build a kit ZIP, fan out a webhook, …
end

ActiveSupport::Notifications.subscribe("unpublished.recording_studio_publishable") do |*args|
  payload = ActiveSupport::Notifications::Event.new(*args).payload
end
```

Manual publish, unpublish, and live field changes go through `Update` / `Transition` (UI, API, and host service calls).

Scheduled go-live and expiry are **time-based reads**. `currently_published?` becomes true when `publish_at` arrives, and false when `unpublish_at` arrives. Status and the window columns stay as they were. `WindowTransitionJob` is the signal for those windows: `Update` enqueues it at `publish_at` / `unpublish_at`, and the job re-reads the parent and emits `published` or `unpublished` if the window still matches. On the publish signal the job stores `first_published_at` when that column is still empty. Hosts need a real Active Job adapter so `wait_until` runs (Solid Queue, Sidekiq). An inline adapter will skip the job while the window is still in the future, then never run it later. A later save while the page is live stores `first_published_at` from `publish_at` if the job did not.

Trash is not a Publishable write. If Trashable hides a published parent, listen to Trashable — this gem does not emit `unpublished` for that. Parent content `revise` (the page body, not the publishable child) also does not emit `revised`; that stays on `recordings.event_created`.

## Public HTTP cache

A published show stays private. Anonymous HTML can change per request (a session, a CSRF token, a CSP nonce, a device cookie), so a shared cache would store the wrong page.

A recordable opts in with `publishable_http_cache(request)`. Return nil for the private response. Return a `RecordingStudioPublishable::HttpCachePolicy` when every anonymous visitor can share one copy:

```ruby
def publishable_http_cache(_request)
  RecordingStudioPublishable::HttpCachePolicy.new(
    public: true,
    max_age: 300,
    stale_while_revalidate: 60,
    etag: "#{id}:#{updated_at.to_i}",
    vary: "Accept-Encoding"
  )
end
```

The gem loads the session first and sets `Current.actor` from the signed-in user when that attribute is still blank. The hook can read `Current.actor`. It is nil for an anonymous request. Return nil when a signed-in viewer should get a private page.

The gem calls the method only after the show is live. It does not call it for a missing recording, a draft, a scheduled page, an unpublished page, or a preview. A nil hook, a missing hook, and those responses send `Cache-Control: private, no-store`. A preview is never cached, even when the recordable would opt in.

A public cacheable page is one shared copy, so it always renders in `I18n.default_locale`. Accept-Language, the `recording_studio_locale` cookie, and a signed-in profile locale do not change that HTML. A response that is not public and cacheable still uses the visitor's locale. Saved HTML is stored only for that public decision. A host that picks the language from the URL, such as `/de/...`, gets the default language on those cacheable pages. There is no opt-out. After upgrading to 1.18.1, purge the public edge cache, including pages that do not use saved HTML. An edge copy can stay translated until `s-maxage` ends.

A public policy sets:

- `Cache-Control: public, max-age=<max_age>, stale-while-revalidate=<seconds>` (`stale-while-revalidate` is omitted when that value is nil)
- `Vary` from `vary`, or `Accept-Encoding` when `vary` is blank
- a strong `ETag`

The etag is a digest of the policy `etag`, the publishable id, status, slug, `I18n.default_locale`, `publish_at`, `unpublish_at`, and `updated_at`. Unpublish, republish, and an edit of the publishable change it. Put the recordable version in `etag` when the body changes on its own. A request whose `If-None-Match` matches that strong etag returns 304 before the inner controller runs. The gem does not write the session and strips `Set-Cookie`.

The public layout must not emit a per-request token on that response. Use `publishable_document_security_tags` in place of `csrf_meta_tags` and `csp_meta_tag`. It emits both tags for every other response, including preview and a recordable that did not opt in. A public policy also drops a nonce-based `Content-Security-Policy` response header and clears the nonce. A policy with no nonce is left in place. Recording Studio 7.16.2's default layout already calls `publishable_document_security_tags` when that helper is defined.

## Edge cache

Browser caching and CDN caching share the same public opt-in. `RecordingStudioCache.configuration.edge_cache.enabled` starts false. While it is false, a public page keeps the browser `Cache-Control` above and sends no `Cache-Tag`.

When edge cache is enabled, that same public live show writes `Cache-Control` and `Cache-Tag` through `RecordingStudioCache::EdgeCache`. Pass `s_maxage:` and `cache_tags:` on `HttpCachePolicy` when the CDN lifetime or tags should differ from the defaults. A recordable can also define `publishable_edge_cache_tags`. Preview, a private policy, a signed-in viewer whose hook returns nil, and an error response never get those headers.

Purge with the publishable helper. It resolves the parent recording, public path, and extra tags, then calls `RecordingStudioCache::EdgeCache.purge`:

```ruby
recording.purge_publishable_edge_cache!(reason: "revise", event: "revised", tags: ["presskit"])
RecordingStudioPublishable.purge_edge_cache!(recording: recording)
recording.purge_publishable_edge_cache!(reason: "workspace", event: "revised", scope: :root)
```

Publishable's subscriber only listens to Publishable's own lifecycle events: `published`, `unpublished`, and `revised`. Those already purge, including when `WindowTransitionJob` makes a scheduled publish or unpublish take effect. Each purge entry keeps a `public_path` string from `Routing.path_for`, including after unpublish, when `published_url` is empty. A live slug change emits two entries: the former path from `previous_state.slug`, then the new path. Hard-deleting a published recording also purges: destroy the publishable child recording, and the gem captures the current slug path before that row disappears. Draft and unpublished hard deletes purge nothing. Trashing or restoring a published parent, and revising parent body content, do not emit those events and do not auto-purge. Call `recording.purge_publishable_edge_cache!` after those changes, the same way Saved HTML asks for `rebuild_saved_html!` after a body edit. After trash, that helper still fills `public_path` from the trashed publishable child. When more than one publishable child is trashed, it prefers the child whose `trashed_at` matches the parent, then the most recently trashed child. Press kits and press centers should call the helper instead of formatting cache tags themselves.

Recording Studio Cache 0.10 delivers each adapter call as a batch: `{ tags:, purges: }`. A host adapter reads `batch[:tags]` and `batch[:purges]`. A single-recording purge sends the recording tag and any extra tags. It does not send the root tag. Pass `scope: :root` when the whole workspace must leave the CDN. Publishable keeps calling `purge`. Hosts that want one adapter call per request or job enable cache `BatchMiddleware` and `BatchJob`. `WindowTransitionJob` and `SavedHtmlRebuildJob` inherit `ActiveJob::Base`, so hosts batch them only via `ActiveSupport.on_load(:active_job) { include RecordingStudioCache::EdgeCache::BatchJob }`, not an `ApplicationJob` include.

Host filters that set cookies are stripped on a public cached page. Skip those filters in the host's own setup when they also change the HTML. The dummy `Article` opts in. `Page` does not, and its public show stays `private, no-store`.

## Anonymous shell and viewer hydration

`RecordingStudioPublishable.configuration.edge_cache_signed_in_shell` starts false. Phase 1 hosts keep the rules above.

When the flag is true, a public published GET or HEAD renders the canonical anonymous HTML shell even if the browser sends session or remember cookies. A cacheable page writes public edge `Cache-Control` through `HttpCachePolicy` and `RecordingStudioCache::EdgeCache`, strips `Set-Cookie`, and omits CSRF meta tags and signed-in markup. Call `publishable_anonymous_shell?` or `publishable_edge_cache_shell?` from a layout when the shell is on. Host `request_actor` and `request_root` hooks must return `nil` when `RecordingStudioPublishable::AnonymousShell.active?(request)` is true, including when those hooks would otherwise read Warden.

The shell stays off, and the response stays `Cache-Control: private, no-store`, when `?_origin=1` is present, when the `recording_studio_locale` cookie is present, when the request is not GET or HEAD, or when the page is private, draft, unpublished, grant-gated, or missing.

While the shell is on, the published HTML is always `I18n.default_locale`. Accept-Language, country, and a signed-in profile locale do not change that cached document. After upgrading to 1.17.2, a host that also uses `publishable_saved_html` should run `rebuild_saved_html!` so a previously saved non-default-locale shell is not served again.

Signed-in chrome comes back from `GET /publishable_viewer/:uuid`. That path never starts with `/published/`, so a CDN rule on `/published/` cannot store it. The endpoint uses the normal Rails session, always sends `Cache-Control: private, no-store` and `Vary: Cookie` (including error responses), and returns:

```json
{
  "signed_in": true,
  "csrf_token": "...",
  "reload_origin": false,
  "fragments": {
    "slot_name": "<html>..."
  }
}
```

A signed-out visitor gets `signed_in: false`, `csrf_token: null`, `reload_origin: false`, and empty `fragments`. An unknown or unpublished uuid returns 404 with the same private headers.

Call `register_viewer_fragment` and `register_viewer_reload_origin` from an initializer. A later registration with the same fragment name, or the same reload-origin `name:` / source location, replaces the earlier one so a reload does not stack duplicates. A fragment provider must authorize record-level access for that actor and recording before it returns HTML.

```ruby
RecordingStudioPublishable.register_viewer_fragment("account_nav") do |controller:, recording:, actor:|
  controller.render_to_string(partial: "shared/account_nav")
end

RecordingStudioPublishable.register_viewer_reload_origin do |recording:, actor:|
  false
end
```

`publishable_hydrate_root` mounts the `publishable-hydrate` Stimulus controller. `publishable_hydrate_slot("account_nav")` marks a region with `data-publishable-hydrate-slot`. The controller reads `viewer_hint_cookie_name` (default `rs_signed_in`). No hint cookie means no hydration request. A stale hint is cleared when the endpoint reports signed out. `reload_origin: true` adds `_origin=1` unless that param is already present. CSRF meta tags are written from `csrf_token`, then matching slots are swapped with the fragment HTML.

The host sets the hint cookie on sign-in. Featured In can set the name to `fi_logged_in`. Press kits, press centers, and followable register their own slots. A host that overrides `app/views/recording_studio/_default_layout_body_end.html.erb`, including Featured In, must keep `<%= publishable_hydrate_root if respond_to?(:publishable_hydrate_root) %>`. The anonymous shell always uses the default locale, so a signed-in profile locale that is not the default makes the viewer payload return `reload_origin: true` when the locale cookie is absent. The origin reload then renders in that viewer's locale.

## Saved HTML

A published show stays private unless the recordable opts in with `publishable_http_cache`, because anonymous HTML can change per request through a session, a CSRF token, a CSP nonce, or a device cookie. Saved HTML is the same opt-in rule, plus `publishable_saved_html`. It is off for every published page until that recordable opts in.

When both hooks are on, Publishable stores the finished anonymous HTML of the live page in RecordingStudioCache. The next anonymous HTML visit can receive that copy without rendering again. That copy stays available when visits are occasional. RecordingStudioCache wraps `Rails.cache`. Do not store this HTML in Recording Studio Artifacts. Artifacts publishes to a separate public URL that would skip Publishable's visibility checks, including embargoed content.

The gem depends on RecordingStudioCache. Saved HTML still stays off until the recordable opts in with `publishable_saved_html`.

```ruby
def publishable_http_cache(_request)
  RecordingStudioPublishable::HttpCachePolicy.new(
    public: true,
    max_age: 300,
    stale_while_revalidate: 60,
    etag: "#{id}:#{updated_at.to_i}",
    vary: "Accept-Encoding"
  )
end

def publishable_saved_html
  RecordingStudioPublishable::SavedHtmlPolicy.new
end
```

Return `nil`, `false`, or leave `publishable_saved_html` off to skip the saved copy. Return `true` or `SavedHtmlPolicy.new` to keep the copy until a rebuild or a delete. Pass `expires_in:` to expire it after that time:

```ruby
def publishable_saved_html
  RecordingStudioPublishable::SavedHtmlPolicy.new(expires_in: 1.hour)
end
```

The saved copy is only the anonymous public HTML page. These requests still render their own response:

- owner previews
- signed-in visitors
- visitors with grants
- early access
- unpublished pages
- JSON, Turbo Stream, XML, and text (406 when that format has no template)

A signed-in viewer is `Current.actor` or `user_signed_in?`. A host whose public HTML changes for a grant or early-access cookie should return nil from `publishable_http_cache` or `publishable_saved_html` on that request.

When the page is edited, call the trigger. It deletes the saved copy at once and rebuilds the page in the background, so the new copy is ready before anyone visits:

```ruby
recording.rebuild_publishable_saved_html!
RecordingStudioPublishable.rebuild_saved_html!(recording)
```

`published`, `unpublished`, and `revised` already enqueue that rebuild, including when `WindowTransitionJob` makes a scheduled publish or unpublish take effect. Parent content `revise` does not emit `revised`. Call the trigger after that edit. An embargo lift emits `embargo_lifted.recording_studio_embargo`. Publishable does not depend on Embargo. The recordable or an integration calls the same trigger when the embargo lifts.

The dummy `Article` opts in. `Page` does not. Press Kits need their own follow-up to opt in and call the trigger.

## Share button

`publishable_share_button(recording, **overrides)` renders a Flatpack share control. The copied value, and every link in the share sheet, is the recording's absolute public page URL. The helper is mixed into every view, so a public page and an embed can both call it.

The button renders only when `recording.currently_published?` is true. That means an active, untrashed publishable child whose status is published, whose `publish_at` is blank or already due, and whose `unpublish_at` is blank or still ahead. A draft, a future `publish_at`, an expired `unpublish_at`, a trashed child, a recording that is not publishable, or a recording with no public URL renders nothing.

The URL comes from `publishable_public_path` / `publishable_public_url`. A path is joined to the request base URL. When that base URL is missing, the helper uses the configured host (`Rails.application.routes.default_url_options`). An absolute public URL is kept as-is. The current page URL, an embed URL, and a preview URL are not used.

The built-in look matches an icon-only secondary md button with the `arrow-up-tray` icon. The label is `recording_studio.publishable.share.label` ("Share"). Icon-only, that label is the accessible name and the tooltip. After a click, Flatpack's clipboard copy shows its own "Copied" text. The share sheet id is `publishable-share-` plus the publishable recording id (or the parent recording id when the child is missing), so a cached page can include the sheet.

Per-call arguments win over `config.share_button`, which wins over the built-in look. Arguments are `mode`, `modal_size`, `destinations`, `style` (or `variant`), `size`, `icon`, `label` (or `text`), `icon_only`, `class`, and other HTML options passed through to the trigger. `text:` sets the visible label. It does not change the copied URL. Style, icon, and label apply to the trigger in both modes.

`mode: :copy` is the default. The trigger is a copy button.

`mode: :modal` opens a `FlatPack::Modal` at `size: :sm`. Pass `modal_size:` (`sm`, `md`, `lg`, `xl`, or `2xl`) per call or in `config.share_button` to use another Flatpack modal size. The trigger, tooltip, copy button, destination buttons, preview heading, and preview text are Flatpack components. The preview title is the publishable social title, then the SEO title, then the recordable title. The preview description is the social description, then the SEO description, then `publishable_description`. The sheet then shows, in the configured order, a full-width primary "Copy link" button, a device share button (hidden until the browser supports `navigator.share`), and secondary full-width LinkedIn, X, Facebook, and Email buttons. Those links use the standard share endpoints with `URI.encode_www_form`. The default destination list is `copy`, `native`, `linkedin`, `x`, `facebook`, `email`. Pass `destinations:` to narrow or reorder it.

```erb
<%= publishable_share_button(recording) %>
<%= publishable_share_button(recording, icon_only: false, style: :primary, label: "Copy link", class: "ms-auto") %>
<%= publishable_share_button(recording, mode: :modal) %>
```

```ruby
RecordingStudioPublishable.configure do |config|
  config.share_button = {
    style: :primary,
    icon: "link",
    icon_only: false,
    label: "Copy link",
    mode: :modal,
    modal_size: :sm,
    destinations: [:copy, :linkedin, :email]
  }
end
```

A host that has a private share button, including presskits' header share button, should call this helper instead.

## Internationalization

The gem ships **English only** in `config/locales/en.yml`. Keys nest under `recording_studio.publishable.*`:

```ruby
t("recording_studio.publishable.hub.title")
t("recording_studio.publishable.actions.publish_now")
t("recording_studio.publishable.flashes.save_failed")
```

Hosts own other languages. Copy `recording_studio.publishable.*` into `config/locales/<locale>.yml` and list that locale in `config.i18n.available_locales`. Do not add `RecordingStudio_Internationalization` as a dependency of this gem — it is optional on the host (the dummy uses it to switch English/French).

Arguments still win. `EditButtonComponent`'s `label:`, `publishable_share_button`'s `label:`, `publishable_head_tags` keyword arguments, and any other passed-in copy override the locale default. The share label is `recording_studio.publishable.share.label`. Modal strings live under `recording_studio.publishable.share.*`.

Stored publish state stays data: slugs, titles, descriptions, canonical URLs, and social card fields are not translated.

The engine public fallback template and staff summary card follow the locale under `recording_studio.publishable.published.*` and `recording_studio.publishable.summary.*`. `Copy.t` always passes an English `default:` from `Copy::ENGLISH`. Dummy docs pages, generator CLI text, OpenAPI/API registration strings, recordable `label`/`plural_label` DSL values, and developer-facing `ArgumentError`s stay English. Hosts override copy by defining the same `recording_studio.publishable.*` keys in their own `config/locales`. The engine does not add an explicit `i18n.load_path` initializer.

Add [Recording Studio Internationalization](https://github.com/bowerbird-app/RecordingStudio_Internationalization) on the host when you want a language selector.

## Dummy app

The dummy host at `test/dummy` pins Recording Studio `~> 7.17` (`v7.17.0`), Accessible `~> 0.71` (`v0.71.0`) (Trashable `~> 1.4` query-only, `require: false`), API `~> 1.34` (`v1.34.0`), Admin `~> 2.35` (`v2.35.0`), Orderable `~> 0.13` (`v0.13.0`), Metrics `~> 0.12` (`require: false`), Flatpack `~> 0.5` (`v0.5.42`), Attachable `~> 0.49` (`v0.49.2`), dummy-only Root Switchable `~> 0.23` (`v0.23.0`) (with Cache `~> 0.11`), and dummy-only Recording Studio Internationalization `~> 0.4` (`v0.4.0`). API and Admin also need Logs `~> 0.10`, Moveable `~> 6.2`, and Icons `~> 0.6`. Those three are not on RubyGems, so the dummy Gemfile names their GitHub tags. Admin, Orderable, Trashable, and Internationalization are dummy-only. The gemspec requires Recording Studio `>= 7.8`, `< 8.0`, Recording Studio API `>= 1.1`, `< 2.0`, Recording Studio Cache `~> 0.11`, Flatpack `>= 0.2.27`, and ViewComponent `>= 4.14`, `< 5`. It does not depend on Accessible or Trashable. Development and the dummy pin Recording Studio `~> 7.17` (`v7.17.0`) and Flatpack `~> 0.5` (`v0.5.42`) so both suites load 7.17.0's default layout. Dummy API config sets `root_type` to `Workspace`. API 1.1 requires Recording Studio `7.1.0` or newer. Recording Studio 6.5 denies a write unless `config.authorize_write` is set. The dummy sets `config.allow_unauthorized_writes` so the test host keeps the previous open writes. Recording Studio 6.9 stores `root_recording_id` on events. The dummy copies migration `20261114090000_add_root_recording_id_to_recording_studio_events`. Internationalization `v0.1.2` required `recording_studio` `~> 4.2`. Dummy tests still switch English and French, so the dummy pins `v0.4.0` (`>= 7.0`, `< 8`) instead. Dummy Accessible uses string roles and the 0.8–0.14 migrations (depends-on recording, invitations, role as string, access constraints, access rules). Grants go through `bootstrap_owner_access!` and `grant_access`. Attachable `v0.23.0` keeps attachment migrations through presentation fields and `root_recording_id`. Image libraries and placements left Attachable in 0.18.0, so the dummy does not register `Library` or `Placement`. Dummy offers English and French. The language selector sits in the top nav on the dummy's own screens, to the left of the workspace switcher. Publish, success, preview, and public screens omit it. French keys live in `test/dummy/config/locales/fr.yml`. The engine does not ship French.

Dummy credentials (`test/dummy/config/credentials.yml.enc`) are encrypted with the shared RecordingStudio_* development master key. Set `RAILS_MASTER_KEY` or put that key in `test/dummy/config/master.key` (gitignored). Keep the encrypted file; do not generate a per-repo dummy key.

Authenticated dummy pages include `RecordingStudio::RootSwitchable::ControllerSupport` and call `recording_studio_layout`. Publishable `config.layout` is `nil`, so screens use Recording Studio 7.17.0's `recording_studio/default_layout`. Dummy does not override that layout. Pages home keeps the workspace switcher and Sign out. Publish hub, Schedule, SEO, Social, success, preview, and the public page keep back and close where those controls belong, and hide the switcher, Sign out, and the language selector. The hub list sits in a card. That list and the job forms use a narrower desktop width and stay left-aligned. Dummy layouts set Flatpack's built-in rounded theme on `<html>` with `lang` and Flatpack copy data (not custom CSS) and load stylesheets in kit order: `flat_pack/variables`, `flat_pack/application`, `flat_pack/rich_text`, then Tailwind. The dummy importmap pins `@hotwired/turbo-rails` and Flatpack controllers with `preload: false`. It does not pin `flat_pack/heroicons`. The engine import map pins `controllers/publishable_share_controller`, `controllers/publishable_quick_actions_controller`, and `controllers/publishable_schedule_controller` with `preload: "application"`. The `application` entry modulepreloads those controllers. Another entry, such as `landing`, keeps the pins and does not modulepreload them. The schedule screen uses `publishable-schedule` for the browser time zone and the empty unpublish placeholder. `app/javascript/application.js` imports Turbo so the host publish dropdown can PATCH in place. `app/assets/config/manifest.js` links the Flatpack stylesheets. Home uses Flatpack Table. Publish settings is a Flatpack hub that starts with Preview or View, then Schedule, SEO, and Social. Dummy Pages and Articles both collect Title and Description. There is no custom sidebar or Dummy publishables landing. Devise keeps its own sign-in layout and the same html theme.

Sign in with `admin@admin.com` / `Password`. In development, `free@admin.com` / `Password` can edit and cannot publish or schedule. That account is the dummy's paid-plan check on `publishable.publish`. The check is not registered in test, so the suite still publishes with no checks. `bin/rails db:seed` creates published, scheduled, and draft pages so screenshots are not empty lists.

## Cloud Agent boot

Cloud Agent Builds run `.cursor/install.sh`, then `.cursor/fetch-skills.sh`.
The install hook provisions a cold image. On a warm snapshot it skips apt,
ruby-build, db:prepare, and tailwind when Ruby, bundle, and Postgres are
already usable. If `RAILS_MASTER_KEY` is set, `install.sh` writes gitignored
`test/dummy/config/master.key` so dummy credentials decrypt. Fetch-skills
always runs last. `.cursor/start.sh` starts PostgreSQL on each boot. Rebuild
with Draft off to load a new pack. See
[Cursor skills in Cloud Agents](docs/cursor-skills.md).

## Documentation

This README and the dummy app are the source of truth for Publishable.
