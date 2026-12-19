# frozen_string_literal: true

require_relative "defaults"
require_relative "description"

module RecordingStudioPublishable
  class Metadata
    def self.live?(publishable)
      return false unless publishable.respond_to?(:currently_published?) && publishable.currently_published?
      return false if publishable.respond_to?(:scheduled_for_future?) && publishable.scheduled_for_future?

      true
    end

    def self.for(recording:, publishable:, recordable: nil)
      new(recording: recording, publishable: publishable, recordable: recordable)
    end

    def initialize(recording:, publishable:, recordable:)
      @recording = recording
      @publishable = publishable
      @recordable = recordable
      @read_defaults = {}
    end

    def document_title
      first(saved(:seo_title), -> { default(:title) }, -> { recordable_title }, saved(:social_title)) ||
        published_page
    end

    def social_title(explicit: nil)
      first(explicit, saved(:social_title), saved(:seo_title), -> { default(:title) }, -> { recordable_title }) ||
        published_page
    end

    def share_title
      first(saved(:social_title), saved(:seo_title), -> { default(:title) }, -> { recordable_title }).to_s
    end

    def meta_description(explicit: nil)
      descriptions.meta(explicit: explicit, fallback: -> { default(:description) })
    end

    def social_description(explicit: nil)
      descriptions.social(explicit: explicit, fallback: -> { default(:description) })
    end

    def site_name
      return unless live?

      typed = default(:site_name)
      return typed if typed.present?

      global_site_name
    end

    def image_url(explicit: nil, attachment_url: nil, attached: false)
      return explicit if explicit.present?
      return attachment_url.presence if attached || attachment_url.present?

      default_image_url
    end

    private

    def live?
      return @live if defined?(@live)

      @live = self.class.live?(@publishable)
    end

    def descriptions
      @descriptions ||= Description.for(publishable: @publishable, recordable: @recordable)
    end

    def default(key)
      return unless live?
      return @read_defaults[key] if @read_defaults.key?(key)

      @read_defaults[key] = defaults.read(key, recording: @recording, live: true)
    end

    def defaults
      @defaults ||= Defaults.for(recordable_type)
    end

    def recordable_type
      return unless @recording.respond_to?(:recordable_type)

      @recording.recordable_type
    end

    def default_image_url
      return unless live?
      return @default_image_url if defined?(@default_image_url)

      typed = default(:image)
      @default_image_url = typed.presence || Defaults.resolve(global_setting(:default_social_image), @recording)
    end

    def global_site_name
      value = global_setting(:site_name)
      return unless value.is_a?(String)

      value.strip.presence
    end

    def global_setting(name)
      config = RecordingStudioPublishable.configuration
      return unless config.respond_to?(name)

      config.public_send(name)
    rescue StandardError
      nil
    end

    def saved(name)
      @publishable&.try(name)
    end

    def recordable_title
      @recordable&.try(:title).to_s.strip.presence
    rescue StandardError
      nil
    end

    def published_page
      Copy.t("fallbacks.published_page")
    end

    def first(*values)
      values.each do |value|
        text = value.respond_to?(:call) ? value.call : value
        string = text.to_s
        return string if string.present?
      end
      nil
    end
  end
end
