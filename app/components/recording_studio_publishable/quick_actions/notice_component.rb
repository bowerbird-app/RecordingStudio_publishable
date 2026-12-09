# frozen_string_literal: true

module RecordingStudioPublishable
  module QuickActions
    # A failed inline publish, or a warning after one that worked, shown as toasts.
    # The region is fixed, so the message stays visible inside a page nav.
    class NoticeComponent < ViewComponent::Base
      def initialize(alert: nil, warnings: [])
        super()
        @alert = alert.presence
        @warnings = Array(warnings).filter_map { |warning| warning.to_s.presence }
      end

      def render?
        alert.present? || warnings.any?
      end

      def call
        render(FlatPack::Toasts::Region::Component.new(data: { controller: "publishable-notice" })) do
          safe_join(toasts)
        end
      end

      private

      attr_reader :alert, :warnings

      def toasts
        pieces = []
        pieces << toast(alert, :danger) if alert.present?
        warnings.each { |warning| pieces << toast(warning, :warning) }
        pieces
      end

      def toast(text, style)
        render(FlatPack::Toast::Component.new(text: text, style: style))
      end
    end
  end
end
