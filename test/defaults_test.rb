# frozen_string_literal: true

require "test_helper"

class DefaultsTest < Minitest::Test
  Defaults = RecordingStudioPublishable::Defaults

  def setup
    @capabilities = (RecordingStudio.configuration.instance_variable_get(:@capabilities) || {}).transform_values(&:dup)
    @capability_options = (RecordingStudio.configuration.instance_variable_get(:@capability_options) || {}).dup
  end

  def teardown
    RecordingStudio.configuration.instance_variable_set(:@capabilities, @capabilities)
    RecordingStudio.configuration.instance_variable_set(:@capability_options, @capability_options)
  end

  def test_to_stores_string_and_callable_defaults
    callable = ->(recording) { recording }
    klass = probe("DefaultsStored")
    klass.include(RecordingStudio::Capabilities::Publishable.to(defaults: {
                                                                  title: "Hello",
                                                                  description: callable,
                                                                  image: nil,
                                                                  site_name: "Notes"
                                                                }))

    options = RecordingStudio.capability_options(:publishable, for: klass).to_h.symbolize_keys
    assert_equal "Hello", options[:defaults][:title]
    assert_equal callable, options[:defaults][:description]
    assert_nil options[:defaults][:image]
    assert_equal "Notes", options[:defaults][:site_name]
  end

  def test_to_rejects_an_unknown_default_key
    error = assert_raises(ArgumentError) do
      probe("DefaultsUnknown").include(
        RecordingStudio::Capabilities::Publishable.to(defaults: { headline: "Nope" })
      )
    end

    assert_includes error.message, "headline"
  end

  def test_to_rejects_a_default_that_is_not_a_string_or_callable
    error = assert_raises(ArgumentError) do
      probe("DefaultsNumber").include(
        RecordingStudio::Capabilities::Publishable.to(defaults: { title: 1 })
      )
    end

    assert_includes error.message, "title"
  end

  def test_to_rejects_defaults_that_are_not_a_hash
    error = assert_raises(ArgumentError) do
      probe("DefaultsList").include(
        RecordingStudio::Capabilities::Publishable.to(defaults: ["title"])
      )
    end

    assert_includes error.message, "hash"
  end

  def test_a_raising_callable_resolves_to_nil
    value = Defaults.resolve(->(*) { raise "private body" }, Object.new)

    assert_nil value
  end

  private

  def probe(name)
    Class.new { define_singleton_method(:name) { name } }
  end
end
