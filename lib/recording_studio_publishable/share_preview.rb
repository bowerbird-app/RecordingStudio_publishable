# frozen_string_literal: true

require_relative "metadata"

module RecordingStudioPublishable
  class SharePreview
    def self.for(recording)
      publishable = recording.respond_to?(:current_publishable) ? recording.current_publishable : nil
      recordable = recording.respond_to?(:recordable) ? recording.recordable : nil
      metadata = Metadata.for(recording: recording, publishable: publishable, recordable: recordable)
      new(
        title: metadata.share_title,
        description: metadata.social_description.to_s,
        image: metadata.image_url(attached: attached?(publishable)).to_s
      )
    end

    def self.attached?(publishable)
      publishable.respond_to?(:social_image_attached?) && publishable.social_image_attached?
    rescue StandardError
      false
    end
    private_class_method :attached?

    def initialize(title:, description:, image: nil)
      @title = title
      @description = description
      @image = image.to_s
    end

    attr_reader :title, :description, :image
  end
end
