# frozen_string_literal: true

require "test_helper"
require "action_view"

class HydrateHelperTest < Minitest::Test
  def setup
    @original_configuration = RecordingStudioPublishable.instance_variable_get(:@configuration)
    RecordingStudioPublishable.reset_configuration!
  end

  def teardown
    RecordingStudioPublishable.instance_variable_set(:@configuration, @original_configuration)
  end

  def test_hydrate_root_is_blank_until_the_shell_is_enabled
    view = helper_view(shell: true, uuid: "abc-123")

    assert_nil view.publishable_hydrate_root
  end

  def test_hydrate_root_emits_stimulus_values_when_the_shell_is_on
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = true
    RecordingStudioPublishable.configuration.viewer_hint_cookie_name = "fi_logged_in"
    view = helper_view(shell: true, uuid: "abc-123")

    html = view.publishable_hydrate_root

    assert_includes html, 'data-controller="publishable-hydrate"'
    assert_includes html, 'data-publishable-hydrate-url-value="/publishable_viewer/abc-123"'
    assert_includes html, 'data-publishable-hydrate-hint-cookie-value="fi_logged_in"'
  end

  def test_hydrate_slot_marks_the_region
    view = helper_view(shell: true, uuid: "abc-123")

    html = view.publishable_hydrate_slot("account_nav") { "Guest" }

    assert_includes html, 'data-publishable-hydrate-slot="account_nav"'
    assert_includes html, "Guest"
  end

  def test_document_security_tags_omit_csrf_on_the_anonymous_shell
    view = helper_view(shell: true, uuid: "abc-123")
    view.define_singleton_method(:csrf_meta_tags) { '<meta name="csrf-token" content="x">' }
    view.define_singleton_method(:csp_meta_tag) { '<meta name="csp-nonce" content="x">' }

    html = view.publishable_document_security_tags

    assert_equal "", html
  end

  private

  def helper_view(shell:, uuid:)
    view = HelperView.new
    view.controller_shell = shell
    recording = Struct.new(:id).new(uuid)
    view.instance_variable_set(:@publishable_recording, recording)
    view
  end

  class HelperView
    include ActionView::Helpers::TagHelper
    include ActionView::Helpers::OutputSafetyHelper
    include RecordingStudioPublishable::HttpCacheHelper
    include RecordingStudioPublishable::HydrateHelper

    attr_accessor :controller_shell

    def controller
      shell = controller_shell
      @controller ||= Object.new.tap do |object|
        object.define_singleton_method(:publishable_anonymous_shell?) { shell }
        object.define_singleton_method(:instance_variable_get) { |_name| nil }
      end
    end

    def recording_studio_publishable
      helpers = Object.new
      helpers.define_singleton_method(:publishable_viewer_path) { |uuid| "/publishable_viewer/#{uuid}" }
      helpers
    end

    def publishable_http_cache_policy
      nil
    end
  end
end
