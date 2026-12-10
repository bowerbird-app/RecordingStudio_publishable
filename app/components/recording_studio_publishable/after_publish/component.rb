# frozen_string_literal: true

module RecordingStudioPublishable
  module AfterPublish
    class Component < ViewComponent::Base
      def initialize(signal:, open_after: nil, toast: false)
        super()
        @signal = signal
        @open_after = open_after.presence
        @toast = toast
      end

      def render?
        toast_markup? || modal?
      end

      def call
        tag.div(id: ROOT_ID) do
          safe_join([toast_region, modal_markup, opener].compact)
        end
      end

      private

      def toast_markup?
        @toast && @signal.toast? && !modal?
      end

      def modal?
        @signal.modal?
      end

      def toast_region
        return unless toast_markup?

        toast_region_markup
      end

      def modal_markup
        return share_modal if @signal.share?
        return host_modal if @signal.host?

        nil
      end

      def share_modal
        render(ShareModal::Component.new(sheet: share_sheet))
      end

      def share_sheet
        face = ShareButton.resolve(RecordingStudioPublishable.configuration.share_button)
        ShareSheet.for(
          @signal.recording,
          url: @signal.share_url,
          destinations: face.destinations,
          modal_size: face.modal_size
        ).with(modal_id: MODAL_ID)
      end

      def host_modal
        render FlatPack::Modal::Component.new(
          id: MODAL_ID,
          navigable: true,
          src: @signal.host_path
        )
      end

      def opener
        return unless modal?

        tag.div(hidden: true, data: opener_data) { toast_template }
      end

      def opener_data
        {
          controller: "publishable-after-publish",
          publishable_after_publish_modal_id_value: MODAL_ID,
          publishable_after_publish_after_value: @open_after
        }.compact
      end

      def toast_template
        return unless @signal.toast?

        tag.template(data: { publishable_after_publish_toast: true }) { toast_region_markup }
      end

      def toast_region_markup
        render(FlatPack::Toasts::Region::Component.new) do
          render(FlatPack::Toast::Component.new(text: @signal.toast_text, style: :success))
        end
      end
    end
  end
end
