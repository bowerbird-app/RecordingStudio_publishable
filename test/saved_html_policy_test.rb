# frozen_string_literal: true

require "test_helper"

class SavedHtmlPolicyTest < Minitest::Test
  def test_expires_in_defaults_to_nil
    policy = RecordingStudioPublishable::SavedHtmlPolicy.new

    assert_nil policy.expires_in
  end

  def test_expires_in_can_be_a_duration
    policy = RecordingStudioPublishable::SavedHtmlPolicy.new(expires_in: 1.hour)

    assert_equal 1.hour, policy.expires_in
  end

  def test_true_from_the_recordable_uses_the_default_policy
    recordable = Struct.new(:publishable_saved_html).new(true)
    policy = RecordingStudioPublishable::SavedHtml.policy_for(recordable)

    assert_instance_of RecordingStudioPublishable::SavedHtmlPolicy, policy
    assert_nil policy.expires_in
  end

  def test_nil_or_false_from_the_recordable_stays_off
    assert_nil RecordingStudioPublishable::SavedHtml.policy_for(Struct.new(:publishable_saved_html).new(nil))
    assert_nil RecordingStudioPublishable::SavedHtml.policy_for(Struct.new(:publishable_saved_html).new(false))
    assert_nil RecordingStudioPublishable::SavedHtml.policy_for(Object.new)
  end
end
