# frozen_string_literal: true

RecordingStudioPublishable.configure do |config|
  # Open Schedule, SEO, and Social in Flatpack navigable modals from the publish
  # control. False keeps those screens as full pages, including their links.
  # Requires Flatpack 0.2.27 or later. A save inside a modal closes it.
  # config.screens_in_modal = false

  # Use a host-app resolver that returns the current actor used for publishable management.
  # config.current_actor_resolver = ->(controller:) { Current.actor || controller.current_user }

  # Authorize management actions against the parent recording.
  # When RecordingStudioAccessible is installed, the default authorizer uses it automatically.
  # config.management_authorizer = lambda do |recording:, actor:, controller:|
  #   actor.present? && RecordingStudioAccessible.authorized?(actor: actor, recording: recording, role: :edit)
  # end

  # Use the host app's preferred default time zone for schedule editing.
  # config.default_time_zone = "UTC"

  # nil uses RecordingStudio.configuration.layout, then recording_studio/default_layout.
  # false renders no layout. A callable is invoked as call(controller:).
  # config.layout = "application"

  # Configure the PageNav close URL used on publishable edit/success screens.
  # Defaults to the host app root path.
  # config.management_close_url_resolver = ->(controller:, recording:) { controller.main_app.root_path }

  # Override the backend controller/action used to prepare and render a parent type
  # on the published route without changing the public URL.
  # The default convention resolves Page -> pages#show, Article -> articles#show.
  # config.register_public_renderer("Page", controller: "pages", action: :show, layout: "application")

  # Change the redirect status used when a stale slug is requested.
  # config.canonical_redirect_status = :moved_permanently

  # App-wide publish dropdown defaults. Per-render class:, menu_class:, and
  # states: still win. The open menu keeps menu_class after FlatPack moves it
  # onto document.body.
  # config.quick_actions_button_class = "uppercase"
  # config.quick_actions_menu_class = "ring-2"
  # config.quick_actions_states = {
  #   draft: { style: :danger, icon: "bell" },
  #   scheduled: { style: :warning, icon: "clock" },
  #   published: { icon_variant: :solid, icon_style: :success }
  # }

  # Optional warnings on a successful publish transition. Return an array of
  # strings. Leave unset and RecordingStudioPublishable.warnings_for returns [].
  # API and MCP add a warnings key only when the array is not empty.
  # config.warnings_for = lambda do |recording:, action:|
  #   []
  # end

  # Share button on a live public page. Copies the absolute public URL.
  # Per-call arguments still win. Defaults are icon-only, secondary, md, arrow-up-tray.
  # config.share_button = { style: :primary, icon: "link", icon_only: false, mode: :modal }

  # Public show stays private, no-store unless the recordable defines
  # publishable_http_cache(request) and returns a public HttpCachePolicy.
  # That shared copy always renders in I18n.default_locale. A private
  # response still uses the visitor's locale.
  # The hook can read Current.actor. Use publishable_document_security_tags
  # in the public layout. A public policy strips Set-Cookie. Skip host
  # filters that change the HTML in the host's own setup.
  # CDN headers stay off until RecordingStudioCache edge_cache.enabled is
  # true. Then a public policy writes Cache-Control and Cache-Tag through
  # RecordingStudioCache::EdgeCache. Purge with
  # recording.purge_publishable_edge_cache!.
  #
  # Saved HTML is a second opt-in on that same recordable:
  # publishable_saved_html returns SavedHtmlPolicy. expires_in nil keeps
  # the copy until rebuild_saved_html! or a delete. RecordingStudioCache
  # must be loaded on the host. See the README.
  #
  # Phase 2 anonymous shell stays off until this is true. Then a public
  # GET/HEAD renders as a signed-out visitor, even with session cookies.
  # That shell always uses I18n.default_locale. ?_origin=1 and the
  # recording_studio_locale cookie stay private and keep the viewer's locale.
  # Hydration reads GET /publishable_viewer/:uuid when the hint cookie is
  # present. Default cookie name is rs_signed_in.
  # Host request_actor / request_root hooks must return nil when
  # RecordingStudioPublishable::AnonymousShell.active?(request).
  # config.edge_cache_signed_in_shell = false
  # config.viewer_hint_cookie_name = "rs_signed_in"
end
