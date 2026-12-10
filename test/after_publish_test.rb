# frozen_string_literal: true

require "test_helper"

class AfterPublishTest < Minitest::Test
  AfterPublish = RecordingStudioPublishable::AfterPublish

  def setup
    @capabilities = (RecordingStudio.configuration.instance_variable_get(:@capabilities) || {}).transform_values(&:dup)
    @capability_options = (RecordingStudio.configuration.instance_variable_get(:@capability_options) || {}).dup
  end

  def teardown
    RecordingStudio.configuration.instance_variable_set(:@capabilities, @capabilities)
    RecordingStudio.configuration.instance_variable_set(:@capability_options, @capability_options)
  end

  def test_toast_and_modal_stay_on_the_publishable_capability
    modal = ->(recording) { "/live/#{recording.id}" }
    klass = probe("AfterPublishStored")
    klass.include(RecordingStudio::Capabilities::Publishable.to(toast: "It's up.", modal: modal))

    options = RecordingStudio.capability_options(:publishable, for: klass).to_h.symbolize_keys
    assert_equal "It's up.", options[:toast]
    assert_equal "/live/9", options[:modal].call(recording(live: true, id: "9"))
  end

  def test_an_unknown_modal_is_rejected
    error = assert_raises(ArgumentError) do
      probe("AfterPublishBadModal").include(RecordingStudio::Capabilities::Publishable.to(modal: :party))
    end

    assert_includes error.message, "modal"
  end

  def test_an_unknown_toast_is_rejected
    error = assert_raises(ArgumentError) do
      AfterPublish.validate!(toast: 1)
    end

    assert_includes error.message, "toast"
  end

  def test_blank_options_show_nothing
    signal = AfterPublish::Config.new(toast: nil, modal: nil).signal_for(
      recording: recording(live: true),
      base_url: "https://press.test"
    )

    refute signal.toast?
    refute signal.modal?
  end

  def test_true_uses_the_default_line
    signal = AfterPublish::Config.new(toast: true, modal: nil).signal_for(
      recording: recording(live: true),
      base_url: "https://press.test"
    )

    assert_equal "Published.", signal.toast_text
    refute signal.modal?
  end

  def test_went_live_is_only_the_step_from_not_live_to_live
    live = recording(live: true)
    draft = recording(live: false)
    later = recording(live: false, scheduled: true)

    assert AfterPublish.went_live?(previous: draft, current: live)
    assert AfterPublish.went_live?(previous: nil, current: live)
    refute AfterPublish.went_live?(previous: live, current: live)
    refute AfterPublish.went_live?(previous: draft, current: later)
    refute AfterPublish.went_live?(previous: live, current: draft)
    refute AfterPublish.went_live?(previous: nil, current: nil)
  end

  def test_a_recording_that_is_not_live_does_not_call_the_host
    calls = 0
    config = AfterPublish::Config.new(toast: true, modal: lambda { |_recording|
      calls += 1
      "/live/1"
    })

    signal = config.signal_for(recording: recording(live: false), base_url: "https://press.test")

    assert_equal 0, calls
    refute signal.toast?
    refute signal.modal?
  end

  def test_a_path_outside_the_app_is_dropped
    config = AfterPublish::Config.new(toast: false, modal: ->(_recording) { "https://evil.test/live" })
    signal = config.signal_for(recording: recording(live: true), base_url: "https://press.test")

    refute signal.modal?
    assert_nil signal.host_path
  end

  def test_a_raising_callable_is_dropped
    config = AfterPublish::Config.new(toast: false, modal: ->(_recording) { raise "no path" })
    signal = config.signal_for(recording: recording(live: true), base_url: "https://press.test")

    refute signal.modal?
  end

  def test_share_without_a_public_path_does_not_invent_a_url
    signal = AfterPublish::Config.new(toast: true, modal: :share).signal_for(
      recording: recording(live: true),
      base_url: "https://press.test"
    )

    assert signal.toast?
    refute signal.share?
    refute signal.modal?
  end

  private

  def probe(name)
    Class.new do
      define_singleton_method(:name) { name }
    end
  end

  def recording(live:, scheduled: false, id: "rec-1")
    Object.new.tap do |record|
      record.define_singleton_method(:currently_published?) { live }
      record.define_singleton_method(:scheduled_for_future?) { scheduled }
      record.define_singleton_method(:id) { id }
    end
  end
end
