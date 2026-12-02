# frozen_string_literal: true

module RecordingStudioPublishable
  module QuickActions
    # The label inside the trigger. Replaced on its own so the trigger node stays.
    class StateComponent < ViewComponent::Base
      def initialize(presenter:, identify: true)
        @presenter = presenter
        @identify = identify
      end

      def call
        tag.span(**span_attributes) { safe_join([icon, label].compact) }
      end

      private

      def span_attributes
        # Block flex, not inline. An inline box adds a line box and the trigger
        # sits higher than the other buttons in an outlined group.
        attributes = {
          class: ClassNames.merge(
            "flex items-center gap-2",
            @presenter.target_classes(:state)
          ),
          data: span_data
        }
        attributes[:id] = @presenter.state_id if @identify
        attributes
      end

      def span_data
        {
          publishable_quick_actions_target: "state",
          style: @presenter.style.to_s,
          press: @presenter.press
        }
      end

      def label
        return if @presenter.trigger_text.blank?

        @presenter.trigger_text
      end

      def icon
        return if @presenter.icon.blank?

        render(FlatPack::Shared::IconComponent.new(**icon_arguments))
      end

      def icon_arguments
        FlatPack::Button::IconOptions.component_arguments(
          name: @presenter.icon,
          size: FlatPack::Button::Component.painted_icon_size(@presenter.size),
          icon_variant: @presenter.icon_variant,
          icon_style: @presenter.icon_style
        )
      end
    end
  end
end
