# frozen_string_literal: true

class LiveCelebrationsController < ApplicationController
  def show
    recording = RecordingStudio::Recording.find_by(id: params[:recording_id])
    return head :not_found if recording.blank?
    return head :not_found unless manager?(recording)
    return head :not_found unless live?(recording)

    @public_url = RecordingStudioPublishable::ShareButtonUrl.absolute(recording, base_url: request.base_url)
    return head :not_found if @public_url.blank?

    @recording = recording
    @page_name = recording.recordable.try(:title).presence
    @modal_id = celebration_modal_id
  end

  private

  def manager?(recording)
    RecordingStudioPublishable.configuration.authorize_management?(
      recording: recording,
      actor: Current.actor,
      controller: self
    )
  end

  def live?(recording)
    recording.currently_published? && !recording.scheduled_for_future?
  end

  def celebration_modal_id
    frame = request.headers["Turbo-Frame"].to_s
    modal_id = RecordingStudioPublishable::AfterPublish::MODAL_ID
    return unless frame == "#{modal_id}-screen"

    modal_id
  end
end
