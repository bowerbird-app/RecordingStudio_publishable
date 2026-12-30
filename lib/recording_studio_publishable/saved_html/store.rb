# frozen_string_literal: true

module RecordingStudioPublishable
  module SavedHtml
    module_function

    def read_for(controller)
      recording = parent_recording(controller)
      return unless recording

      RecordingStudioCache.read(recording, ENTRY, vary: vary_for(recording))
    rescue StandardError
      nil
    end

    def write_for(controller, html)
      write(parent_recording(controller), html)
    end

    def write(recording, html)
      return unless cache_available? && recording && html.present?

      policy = policy_for(recording.recordable)
      persist(recording, html, policy) if policy
    rescue StandardError
      nil
    end

    def persist(recording, html, policy)
      RecordingStudioCache.write(
        recording,
        ENTRY,
        html,
        vary: vary_for(recording),
        expires_in: policy.expires_in
      )
    end

    def delete_for(recording)
      recording = parent_recording_for(recording)
      return unless cache_available? && recording

      RecordingStudioCache.delete(recording, ENTRY, vary: vary_for(recording))
      RecordingStudioCache.delete(recording, ENTRY, vary: vary_without_locale(recording))
    rescue StandardError
      nil
    end

    def vary_for(recording)
      vary_without_locale(recording).merge(default_locale: I18n.default_locale.to_s)
    end

    def vary_without_locale(recording)
      publishable = recording.current_publishable
      recordable = recording.recordable
      {
        publishable_id: publishable&.id,
        publishable_updated_at: stamp(publishable&.updated_at),
        recordable_updated_at: stamp(recordable.updated_at)
      }
    end

    def stamp(time)
      time.respond_to?(:utc) ? time.utc.iso8601(6) : time.to_s
    end
  end
end
