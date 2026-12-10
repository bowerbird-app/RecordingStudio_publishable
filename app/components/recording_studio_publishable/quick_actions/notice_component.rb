# frozen_string_literal: true

module RecordingStudioPublishable
  module QuickActions
    # A failed inline publish, a warning after one that worked, or the
    # after-publish line, shown as toasts. The region is fixed, so the message
    # stays visible inside a page nav.
    class NoticeComponent < ViewComponent::Base
      def initialize(alert: nil, warnings: [], success: nil)
        super()
        @alert = alert.presence
        @warnings = Array(warnings).filter_map { |warning| warning.to_s.presence }
        @success = success.presence
      end

      def render?
        alert.present? || warnings.any? || success.present?
      end

      def call
        render(FlatPack::Toasts::Region::Component.new(data: { controller: "publishable-notice" })) do
          safe_join(toasts)
        end
      end

      private

      attr_reader :alert, :warnings, :success

      def toasts
        pieces = []
        pieces << toast(alert, :danger) if alert.present?
        warnings.each { |warning| pieces << toast(warning, :warning) }
        pieces << toast(success, :success) if success.present?
        pieces
      end

      def toast(text, style)
        render(FlatPack::Toast::Component.new(text: text, style: style))
      end
    end
  end
end
