# frozen_string_literal: true

require "active_job"

module RecordingStudioPublishable
  # Rebuilds the saved anonymous HTML after a trigger, a publish, or a window.
  class SavedHtmlRebuildJob < ActiveJob::Base
    queue_as :default

    def perform(parent_recording_id)
      recording = RecordingStudio::Recording.find_by(id: parent_recording_id)
      SavedHtml.rebuild!(recording) if recording
    end
  end
end
