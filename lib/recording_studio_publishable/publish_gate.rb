# frozen_string_literal: true

module RecordingStudioPublishable
  module PublishGate
    NAME = "publishable.publish"

    module_function

    def denial(parent_recording:, actor:, status:, publish_at:)
      decision = RecordingStudio::GateRun.call(
        NAME,
        actor: actor,
        recording: parent_recording,
        status: status,
        publish_at: publish_at
      )
      decision if decision.denied?
    end

    def message(decision)
      reason = decision.reason.to_s.strip
      return reason unless reason.empty?

      Copy.t("flashes.publish_denied")
    end
  end
end
