# frozen_string_literal: true

module RecordingStudioPublishable
  module AfterPublish
    MODAL_ID = "publishable-after-publish"
    ROOT_ID = "publishable-after-publish-root"
    SHARE = :share

    Signal = Data.define(:toast_text, :share_url, :host_path, :recording) do
      def toast?
        toast_text.present?
      end

      def share?
        share_url.present?
      end

      def host?
        host_path.present?
      end

      def modal?
        share? || host?
      end

      def self.none
        new(toast_text: nil, share_url: nil, host_path: nil, recording: nil)
      end
    end

    class Config
      def self.for(recordable_type)
        new(**slice(capability_options(recordable_type)))
      end

      def self.validate!(options)
        return unless options.key?(:toast) || options.key?(:modal)

        new(**slice(options))
      end

      def self.slice(options)
        hash = options.to_h.symbolize_keys
        { toast: hash[:toast], modal: hash[:modal] }
      end

      def self.capability_options(recordable_type)
        return {} unless defined?(RecordingStudio) && RecordingStudio.respond_to?(:capability_options)

        RecordingStudio.capability_options(:publishable, for: recordable_type).to_h
      rescue StandardError
        {}
      end

      def initialize(toast:, modal:)
        @toast = parse_toast(toast)
        @modal = parse_modal(modal)
      end

      def signal_for(recording:, base_url:)
        return Signal.none unless live?(recording)

        Signal.new(
          toast_text: toast_text,
          share_url: share_url_for(recording, base_url),
          host_path: host_path_for(recording),
          recording: recording
        )
      end

      def toast_text
        return if @toast.nil?
        return Copy.t("flashes.published") if @toast == true

        @toast
      end

      private

      def live?(recording)
        return false unless recording.respond_to?(:currently_published?) && recording.currently_published?
        return false if recording.respond_to?(:scheduled_for_future?) && recording.scheduled_for_future?

        true
      end

      def share_url_for(recording, base_url)
        return unless @modal == SHARE

        url = ShareButtonUrl.absolute(recording, base_url: base_url)
        url if url.present?
      end

      def host_path_for(recording)
        return unless @modal.respond_to?(:call)

        safe_path(@modal.call(recording))
      rescue StandardError => e
        log_host_path(e)
        nil
      end

      def parse_toast(value)
        return if value.nil? || value == false
        return true if value == true

        text = value.respond_to?(:to_str) ? value.to_str : nil
        return text if text.present?

        raise ArgumentError, "toast must be true or a string"
      end

      def parse_modal(value)
        return if value.nil? || value == false
        return value if value.respond_to?(:call)
        return SHARE if value.respond_to?(:to_sym) && value.to_sym == SHARE

        raise ArgumentError, "modal must be :share or a callable"
      end

      def safe_path(value)
        path = value.respond_to?(:to_str) ? value.to_str : nil
        return if path.blank?
        return unless path.start_with?("/")
        return if path.start_with?("//")
        return if path.match?(%r{://|\\|\s|[\u0000-\u001f]})

        path
      end

      def log_host_path(error)
        return unless defined?(Rails) && Rails.respond_to?(:logger) && Rails.logger

        Rails.logger.error(
          "[RecordingStudioPublishable::AfterPublish] #{error.class}: #{error.message}"
        )
      end
    end

    module_function

    def went_live?(previous:, current:)
      live_publishable?(current) && !live_publishable?(previous)
    end

    def live_publishable?(publishable)
      return false if publishable.blank?
      return false unless publishable.respond_to?(:currently_published?) && publishable.currently_published?
      return false if publishable.respond_to?(:scheduled_for_future?) && publishable.scheduled_for_future?

      true
    end

    def for(recordable_type)
      Config.for(recordable_type)
    end

    def validate!(options)
      Config.validate!(options)
    end
  end
end
