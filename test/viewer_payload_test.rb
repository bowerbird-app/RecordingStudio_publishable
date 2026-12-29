# frozen_string_literal: true

require "test_helper"

class ViewerPayloadTest < Minitest::Test
  def setup
    @original_configuration = RecordingStudioPublishable.instance_variable_get(:@configuration)
    RecordingStudioPublishable.reset_configuration!
    RecordingStudioPublishable.configuration.current_actor_resolver = ->(controller:) { controller.actor }
  end

  def teardown
    RecordingStudioPublishable.instance_variable_set(:@configuration, @original_configuration)
  end

  def test_signed_out_payload_is_empty
    controller = FakeController.new(signed_in: false, actor: nil)
    recording = FakePublishableRecording.new

    payload = RecordingStudioPublishable::ViewerPayload.build(
      controller: controller,
      publishable_recording: recording
    )

    assert_equal false, payload["signed_in"]
    assert_nil payload["csrf_token"]
    assert_equal false, payload["reload_origin"]
    assert_equal({}, payload["fragments"])
  end

  def test_signed_in_payload_includes_csrf_fragments_and_reload_origin
    actor = Object.new
    controller = FakeController.new(signed_in: true, actor: actor, csrf_token: "csrf-123")
    recording = FakePublishableRecording.new
    RecordingStudioPublishable.register_viewer_fragment("account_nav") do |actor:, **|
      "<span>#{actor.object_id}</span>"
    end
    RecordingStudioPublishable.register_viewer_reload_origin do |actor:, **|
      actor.equal?(actor)
    end

    payload = RecordingStudioPublishable::ViewerPayload.build(
      controller: controller,
      publishable_recording: recording
    )

    assert_equal true, payload["signed_in"]
    assert_equal "csrf-123", payload["csrf_token"]
    assert_equal true, payload["reload_origin"]
    assert_equal "<span>#{actor.object_id}</span>", payload.dig("fragments", "account_nav")
  end

  def test_reload_origin_stays_false_when_no_check_matches
    controller = FakeController.new(signed_in: true, actor: Object.new, csrf_token: "csrf-123")
    RecordingStudioPublishable.register_viewer_reload_origin { false }

    payload = RecordingStudioPublishable::ViewerPayload.build(
      controller: controller,
      publishable_recording: FakePublishableRecording.new
    )

    assert_equal false, payload["reload_origin"]
  end

  class FakeController
    def initialize(signed_in:, actor:, csrf_token: nil)
      @signed_in = signed_in
      @actor = actor
      @csrf_token = csrf_token
    end

    def user_signed_in?
      @signed_in
    end

    def current_user
      @actor
    end

    def form_authenticity_token
      @csrf_token
    end

    attr_reader :actor
  end

  class FakePublishableRecording
    def parent_recording
      :parent
    end
  end
end
