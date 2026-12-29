# frozen_string_literal: true

module RecordingStudioPublishable
  class PublishableViewersController < ApplicationController
    skip_before_action :authenticate_user!, raise: false
    before_action :write_private_headers
    around_action :keep_private_headers

    def show
      publishable_recording = find_publishable_recording
      unless live_publishable?(publishable_recording)
        head :not_found
        return
      end

      render json: ViewerPayload.build(controller: self, publishable_recording: publishable_recording)
    end

    private

    def find_publishable_recording
      uuid = params[:uuid].presence
      return unless uuid

      RecordingStudio::Recording.kept.find_by(
        id: uuid,
        recordable_type: RecordingStudioPublishable::Publishable.name
      )
    end

    def live_publishable?(publishable_recording)
      publishable = publishable_recording&.recordable
      publishable.respond_to?(:currently_published?) && publishable.currently_published?
    end

    def keep_private_headers
      yield
    ensure
      write_private_headers
    end

    def write_private_headers
      HttpCache.private_no_store!(response)
      response.set_header("Vary", "Cookie")
    end
  end
end
