# frozen_string_literal: true

require "test_helper"

class ConfigurationTest < Minitest::Test
  def setup
    @original_configuration = RecordingStudioPublishable.instance_variable_get(:@configuration)
    @original_capabilities = snapshot_capability_map
    @original_capability_options = snapshot_capability_options
    RecordingStudioPublishable.reset_configuration!
  end

  def teardown
    RecordingStudioPublishable.instance_variable_set(:@configuration, @original_configuration)
    restore_capability_state!
  end

  def snapshot_capability_map
    current = RecordingStudio.configuration.instance_variable_get(:@capabilities) || {}
    current.transform_values(&:dup)
  end

  def snapshot_capability_options
    (RecordingStudio.configuration.instance_variable_get(:@capability_options) || {}).dup
  end

  def restore_capability_state!
    RecordingStudio.configuration.instance_variable_set(:@capabilities, @original_capabilities)
    RecordingStudio.configuration.instance_variable_set(:@capability_options, @original_capability_options)
  end

  def test_register_public_path_persists_template_by_recordable_type
    RecordingStudioPublishable.configuration.register_public_path("Page", path: "/pages/:uuid/:slug")

    assert_equal "/pages/:uuid/:slug", RecordingStudioPublishable.configuration.public_path_for("Page")
    assert_equal "/published/:uuid/:slug", RecordingStudioPublishable.configuration.public_path_for("UnknownType")
  end

  def test_register_public_renderer_persists_controller_action_and_layout
    RecordingStudioPublishable.configuration.register_public_renderer(
      "Page",
      controller: "pages",
      action: :show,
      layout: "flat_pack_sidebar"
    )

    assert_equal "pages", RecordingStudioPublishable.configuration.public_controller_for("Page")
    assert_equal :show, RecordingStudioPublishable.configuration.public_action_for("Page")
    assert_equal "flat_pack_sidebar", RecordingStudioPublishable.configuration.public_layout_for("Page")
    assert_equal "pages/show", RecordingStudioPublishable.configuration.public_template_for("Page")
  end

  def test_register_public_renderer_persists_path_template_when_provided
    RecordingStudioPublishable.configuration.register_public_renderer(
      "Article",
      controller: "articles",
      action: :show,
      path: "/blogs/:uuid/:slug"
    )

    assert_equal "/blogs/:uuid/:slug", RecordingStudioPublishable.configuration.public_path_for("Article")
  end

  def test_to_defaults_do_not_override_an_existing_custom_path
    RecordingStudioPublishable.configuration.register_public_path("PublishablePathProbe", path: "/blogs/:uuid/:slug")

    Class.new do
      def self.name
        "PublishablePathProbe"
      end

      include RecordingStudio::Capabilities::Publishable.to
    end

    assert_equal "/blogs/:uuid/:slug", RecordingStudioPublishable.configuration.public_path_for("PublishablePathProbe")
  end

  def test_register_public_path_rejects_templates_without_uuid
    error = assert_raises(ArgumentError) do
      RecordingStudioPublishable.configuration.register_public_path("Article", path: "/blogs/:slug")
    end

    assert_includes error.message, ":uuid"
  end

  def test_layout_defaults_to_nil
    assert_nil RecordingStudioPublishable.configuration.layout
  end

  def test_layout_accepts_a_string_false_and_a_keyword_callable
    RecordingStudioPublishable.configuration.layout = "admin"
    assert_equal "admin", RecordingStudioPublishable.configuration.layout

    RecordingStudioPublishable.configuration.layout = false
    assert_equal false, RecordingStudioPublishable.configuration.layout

    callable = ->(controller:) { controller }
    RecordingStudioPublishable.configuration.layout = callable
    assert_equal callable, RecordingStudioPublishable.configuration.layout
  end

  def test_layout_rejects_invalid_values_and_keeps_the_previous_setting
    callable = ->(controller:) { controller }
    RecordingStudioPublishable.configuration.layout = callable

    assert_raises(ArgumentError) { RecordingStudioPublishable.configuration.layout = "  " }
    assert_equal callable, RecordingStudioPublishable.configuration.layout
    assert_raises(ArgumentError) { RecordingStudioPublishable.configuration.layout = ->(controller) { "admin" } }
    assert_equal callable, RecordingStudioPublishable.configuration.layout
    assert_raises(ArgumentError) { RecordingStudioPublishable.configuration.layout = 1 }
    assert_equal callable, RecordingStudioPublishable.configuration.layout
  end

  def test_controllers_do_not_hardcode_a_recording_studio_layout
    assert_empty RecordingStudio::Layout.hardcoded_layout_paths(RecordingStudioPublishable::Engine.root)
  end

  def test_layout_has_no_default_layout_alias
    refute_respond_to RecordingStudioPublishable.configuration, :default_layout
    refute_respond_to RecordingStudioPublishable.configuration, :default_layout=
  end

  def test_default_public_renderer_uses_recordable_type_convention
    assert_equal "pages", RecordingStudioPublishable.configuration.public_controller_for("Page")
    assert_equal :show, RecordingStudioPublishable.configuration.public_action_for("Page")
    assert_equal "pages/show", RecordingStudioPublishable.configuration.public_template_for("Page")
  end

  def test_site_name_and_default_social_image_default_to_nil
    assert_nil RecordingStudioPublishable.configuration.site_name
    assert_nil RecordingStudioPublishable.configuration.default_social_image
  end

  def test_site_name_stores_a_stripped_string
    RecordingStudioPublishable.configuration.site_name = " Studio "

    assert_equal "Studio", RecordingStudioPublishable.configuration.site_name

    RecordingStudioPublishable.configuration.site_name = "  "
    assert_nil RecordingStudioPublishable.configuration.site_name
    assert_raises(ArgumentError) { RecordingStudioPublishable.configuration.site_name = :studio }
    assert_nil RecordingStudioPublishable.configuration.site_name
  end

  def test_default_social_image_stores_a_string_or_callable
    RecordingStudioPublishable.configuration.default_social_image = " https://cdn.example/a.png "

    assert_equal "https://cdn.example/a.png", RecordingStudioPublishable.configuration.default_social_image

    callable = ->(recording) { recording }
    RecordingStudioPublishable.configuration.default_social_image = callable
    assert_equal callable, RecordingStudioPublishable.configuration.default_social_image

    RecordingStudioPublishable.configuration.default_social_image = nil
    assert_nil RecordingStudioPublishable.configuration.default_social_image
    assert_raises(ArgumentError) { RecordingStudioPublishable.configuration.default_social_image = 1 }
    assert_nil RecordingStudioPublishable.configuration.default_social_image
  end

  def test_schedule_and_seo_capabilities_default_to_true
    klass = Class.new do
      def self.name
        "PublishableCapabilityDefaults"
      end

      include RecordingStudio::Capabilities::Publishable.to
    end

    refute_respond_to klass, :recording_studio_publishable_schedule_enabled
    refute_respond_to klass, :recording_studio_publishable_seo_enabled
    assert_equal true, RecordingStudioPublishable.configuration.schedule_enabled_for(klass)
    assert_equal true, RecordingStudioPublishable.configuration.seo_enabled_for(klass)
  end

  def test_schedule_and_seo_capabilities_can_be_disabled_from_model_dsl
    klass = Class.new do
      def self.name
        "PublishableCapabilityOptOut"
      end

      include RecordingStudio::Capabilities::Publishable.to(schedule: false, seo: false)
    end

    refute_respond_to klass, :recording_studio_publishable_schedule_enabled
    refute_respond_to klass, :recording_studio_publishable_seo_enabled
    assert_equal false, RecordingStudioPublishable.configuration.schedule_enabled_for(klass)
    assert_equal false, RecordingStudioPublishable.configuration.seo_enabled_for(klass)
  end

  def test_merge_updates_known_attributes
    RecordingStudioPublishable.configuration.merge!(
      default_time_zone: "Pacific Time (US & Canada)",
      layout: "application",
      canonical_redirect_status: :moved_permanently
    )

    assert_equal "Pacific Time (US & Canada)", RecordingStudioPublishable.configuration.default_time_zone
    assert_equal "application", RecordingStudioPublishable.configuration.layout
    assert_equal :moved_permanently, RecordingStudioPublishable.configuration.canonical_redirect_status
  end

  def test_default_management_authorizer_denies_without_access_adapter
    result = RecordingStudioPublishable.configuration.authorize_management?(
      recording: Object.new,
      actor: Object.new,
      controller: nil
    )

    assert_equal false, result
  end

  def test_management_close_url_defaults_to_root_path
    main_app = Struct.new(:root_path).new("/dashboard")
    controller = Struct.new(:main_app).new(main_app)

    result = RecordingStudioPublishable.configuration.management_close_url_for(
      controller: controller,
      recording: nil
    )

    assert_equal "/dashboard", result
  end

  def test_management_close_url_can_be_overridden
    RecordingStudioPublishable.configuration.management_close_url_resolver = lambda do |controller:, recording:|
      "/workspace/#{recording.id}"
    end

    recording = Struct.new(:id).new(42)
    result = RecordingStudioPublishable.configuration.management_close_url_for(
      controller: Object.new,
      recording: recording
    )

    assert_equal "/workspace/42", result
  end

  def test_screens_in_modal_defaults_to_false
    configuration = RecordingStudioPublishable::Configuration.new

    refute configuration.screens_in_modal?
    configuration.screens_in_modal = true
    assert configuration.screens_in_modal?

    error = assert_raises(ArgumentError) { configuration.screens_in_modal = "yes" }
    assert_includes error.message, "true or false"
  end

  def test_quick_actions_states_normalize_string_keys
    RecordingStudioPublishable.configuration.quick_actions_button_class = "config-publish-button"
    RecordingStudioPublishable.configuration.quick_actions_menu_class = "config-publish-menu"
    RecordingStudioPublishable.configuration.quick_actions_states = {
      "draft" => { "style" => "danger", "icon" => "bell_alert" },
      "published" => {
        "icon_variant" => "solid",
        "icon_style" => "success"
      }
    }

    assert_equal "config-publish-button", RecordingStudioPublishable.configuration.quick_actions_button_class
    assert_equal "config-publish-menu", RecordingStudioPublishable.configuration.quick_actions_menu_class
    state = RecordingStudioPublishable.configuration.quick_actions_state(:draft)
    assert_equal({ style: :danger, icon: "bell-alert" }, state)
    published = RecordingStudioPublishable.configuration.quick_actions_state(:published)
    assert_equal({ icon_variant: :solid, icon_style: :success }, published)
  end

  def test_warnings_for_returns_empty_array_when_nothing_is_registered
    recording = Object.new

    assert_nil RecordingStudioPublishable.configuration.warnings_for
    assert_equal [], RecordingStudioPublishable.warnings_for(recording: recording, action: "publish")
    assert_equal [], RecordingStudioPublishable.configuration.collect_warnings(recording: recording, action: :publish)
  end

  def test_warnings_for_returns_registered_strings
    recording = Object.new
    RecordingStudioPublishable.configuration.warnings_for = lambda do |recording:, action:|
      next [] unless action == "publish"

      ["#{recording.object_id} is hidden until the embargo lifts."]
    end

    assert_equal(
      ["#{recording.object_id} is hidden until the embargo lifts."],
      RecordingStudioPublishable.warnings_for(recording: recording, action: :publish)
    )
    assert_equal [], RecordingStudioPublishable.warnings_for(recording: recording, action: "unpublish")
  end

  def test_warnings_for_treats_a_string_blanks_and_errors_as_empty_or_wrapped
    recording = Object.new
    RecordingStudioPublishable.configuration.warnings_for = ->(**) { "Hold the homepage." }

    warnings = RecordingStudioPublishable.warnings_for(recording: recording, action: "publish")
    assert_equal ["Hold the homepage."], warnings

    RecordingStudioPublishable.configuration.warnings_for = ->(**) { ["", "  ", nil] }
    assert_equal [], RecordingStudioPublishable.warnings_for(recording: recording, action: "publish")

    RecordingStudioPublishable.configuration.warnings_for = ->(**) { { text: "nope" } }
    assert_equal [], RecordingStudioPublishable.warnings_for(recording: recording, action: "publish")

    RecordingStudioPublishable.configuration.warnings_for = ->(**) { raise "boom" }
    assert_equal [], RecordingStudioPublishable.warnings_for(recording: recording, action: "publish")
  end

  def test_configuration_has_no_hook_registry
    configuration = RecordingStudioPublishable.configuration

    refute_respond_to configuration, :hooks
    refute_includes configuration.to_h, :hooks_registered
    refute defined?(RecordingStudioPublishable::Hooks)
    refute defined?(RecordingStudioPublishable::Services::BaseService)
  end

  def test_quick_actions_states_reject_unknown_state_keys_and_icons
    error = assert_raises(ArgumentError) do
      RecordingStudioPublishable.configuration.quick_actions_states = { live: { style: :primary } }
    end
    assert_includes error.message, "live"

    error = assert_raises(ArgumentError) do
      RecordingStudioPublishable.configuration.quick_actions_states = { draft: { color: "red" } }
    end
    assert_includes error.message, "color"

    error = assert_raises(ArgumentError) do
      RecordingStudioPublishable.configuration.quick_actions_states = { draft: { icon: "Bell Icon" } }
    end
    assert_includes error.message, "Bell Icon"

    error = assert_raises(ArgumentError) do
      RecordingStudioPublishable.configuration.quick_actions_states = { draft: { icon_variant: :chunky } }
    end
    assert_includes error.message, "chunky"

    error = assert_raises(ArgumentError) do
      RecordingStudioPublishable.configuration.quick_actions_states = { draft: { icon_style: :neon } }
    end
    assert_includes error.message, "neon"
  end

  def test_edge_cache_signed_in_shell_defaults_to_false
    configuration = RecordingStudioPublishable::Configuration.new

    refute configuration.edge_cache_signed_in_shell?
    configuration.edge_cache_signed_in_shell = true
    assert configuration.edge_cache_signed_in_shell?
    error = assert_raises(ArgumentError) { configuration.edge_cache_signed_in_shell = "yes" }
    assert_includes error.message, "true or false"
  end

  def test_viewer_hint_cookie_name_defaults_and_rejects_blank
    configuration = RecordingStudioPublishable::Configuration.new

    assert_equal "rs_signed_in", configuration.viewer_hint_cookie_name
    configuration.viewer_hint_cookie_name = "fi_logged_in"
    assert_equal "fi_logged_in", configuration.viewer_hint_cookie_name
    assert_raises(ArgumentError) { configuration.viewer_hint_cookie_name = "  " }
  end

  def test_register_viewer_fragment_and_reload_origin
    configuration = RecordingStudioPublishable::Configuration.new
    fragment = ->(**) { "<p>Hi</p>" }
    reload_check = ->(**) { true }

    configuration.register_viewer_fragment("account_nav", fragment)
    configuration.register_viewer_reload_origin(reload_check)

    assert_equal fragment, configuration.viewer_fragment_providers["account_nav"]
    assert_equal [reload_check], configuration.viewer_reload_origin_checks.values
    configuration.register_viewer_reload_origin(reload_check, name: "embargo")
    configuration.register_viewer_reload_origin(reload_check, name: "embargo")
    assert_equal reload_check, configuration.viewer_reload_origin_checks["embargo"]
    assert_equal 2, configuration.viewer_reload_origin_checks.size
    assert_raises(ArgumentError) { configuration.register_viewer_fragment(" ", fragment) }
    assert_raises(ArgumentError) { configuration.register_viewer_fragment("nav", nil) }
  end
end
