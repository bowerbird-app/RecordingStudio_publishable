# frozen_string_literal: true

RecordingStudioPublishable.configure do |config|
  # nil falls through to RecordingStudio.configuration.layout, then
  # recording_studio/default_layout. Do not hard-code that layout name.
  config.layout = nil
  config.screens_in_modal = true
  config.site_name = "Studio"
  config.default_social_image = "https://example.test/studio-card.png"

  config.management_authorizer = lambda do |recording:, actor:, **|
    actor.present? &&
      recording.present? &&
      defined?(RecordingStudioAccessible) &&
      RecordingStudioAccessible.authorized?(actor: actor, recording: recording, role: :edit)
  end

  config.management_close_url_resolver = lambda do |controller:, recording:, **|
    controller.main_app.root_path
  end
end

if Rails.env.development?
  RecordingStudio.register_gate("publishable.publish", "dummy.paid_plan") do |actor:, **|
    email = actor.respond_to?(:email) ? actor.email : nil
    next true unless email == "free@admin.com"

    RecordingStudio::GateDecision.deny(
      code: :paid_plan,
      reason: "Publishing is part of the paid plan."
    )
  end
end
