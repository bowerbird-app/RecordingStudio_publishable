# frozen_string_literal: true

require "action_view"
require "loofah"

module RecordingStudioPublishable
  class Description
    META_LENGTH = 160
    SOCIAL_LENGTH = 200
    LENGTH = META_LENGTH

    def self.for(publishable:, recordable:)
      new(publishable: publishable, recordable: recordable)
    end

    def initialize(publishable:, recordable:)
      @publishable = publishable
      @recordable = recordable
    end

    def meta(explicit: nil, fallback: nil)
      chosen = first_present(explicit, read(:seo_description))
      return chosen if chosen

      supplied(fallback, META_LENGTH) || clip(recordable_plain, META_LENGTH)
    end

    def social(explicit: nil, fallback: nil)
      chosen = first_present(explicit, read(:social_description), read(:seo_description))
      return chosen if chosen

      supplied(fallback, SOCIAL_LENGTH) || clip(recordable_plain, SOCIAL_LENGTH)
    end

    private

    def read(name)
      @publishable&.try(name)
    end

    def first_present(*values)
      values.each do |value|
        text = value.to_s
        return text if text.present?
      end
      nil
    end

    def supplied(fallback, length)
      raw = fallback.respond_to?(:call) ? fallback.call : fallback
      clip(sanitize(raw), length)
    rescue StandardError
      nil
    end

    def recordable_plain
      return @recordable_plain if defined?(@recordable_plain)

      @recordable_plain = sanitize(recordable_description_value)
    end

    def clip(text, length)
      return if text.blank?

      text.truncate(length, separator: /\s/, omission: "")
    end

    def sanitize(raw)
      return if raw.nil?

      text = ActionView::Base.full_sanitizer.sanitize(without_hidden_markup(raw)).squish
      text.presence
    end

    def without_hidden_markup(raw)
      fragment = Loofah.fragment(raw.to_s)
      fragment.css("script, style").remove
      fragment.to_html
    end

    def recordable_description_value
      return if @recordable.blank?

      @recordable.try(:publishable_description)
    rescue StandardError
      nil
    end
  end
end
