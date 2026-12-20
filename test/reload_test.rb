# frozen_string_literal: true

require "test_helper"

class ReloadTest < Minitest::Test
  Reload = RecordingStudioPublishable::Reload

  def setup
    @capabilities = (RecordingStudio.configuration.instance_variable_get(:@capabilities) || {}).transform_values(&:dup)
    @capability_options = (RecordingStudio.configuration.instance_variable_get(:@capability_options) || {}).dup
  end

  def teardown
    RecordingStudio.configuration.instance_variable_set(:@capabilities, @capabilities)
    RecordingStudio.configuration.instance_variable_set(:@capability_options, @capability_options)
  end

  def test_reload_stays_off_unless_the_type_asks
    klass = probe("ReloadDefault")
    klass.include(RecordingStudio::Capabilities::Publishable.to)

    refute Reload.enabled_for?(klass)
    refute Reload.requested?({}, klass)
  end

  def test_publishable_to_stores_reload
    klass = probe("ReloadStored")
    klass.include(RecordingStudio::Capabilities::Publishable.to(reload: true))

    options = RecordingStudio.capability_options(:publishable, for: klass).to_h.symbolize_keys
    assert_equal true, options[:reload]
    assert Reload.enabled_for?(klass)
    assert Reload.requested?({}, klass)
  end

  def test_a_request_flag_wins_over_the_type
    klass = probe("ReloadOverride")
    klass.include(RecordingStudio::Capabilities::Publishable.to(reload: true))

    refute Reload.requested?({ reload: "0" }, klass)
    assert Reload.requested?({ reload: "1" }, probe("ReloadOff"))
  end

  def test_an_unknown_reload_is_rejected
    error = assert_raises(ArgumentError) do
      probe("ReloadBad").include(RecordingStudio::Capabilities::Publishable.to(reload: "yes"))
    end

    assert_includes error.message, "reload"
  end

  def probe(name)
    Class.new do
      define_singleton_method(:name) { name }
    end
  end
end
