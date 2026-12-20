# frozen_string_literal: true

module RecordingStudioPublishable
  module QuickActions
    class Component < ViewComponent::Base
      BUTTON_SIZES = %i[sm md lg].freeze
      MENU_HOOK_CLASS = "publishable-quick-actions-menu"

      def initialize(recording:, size: :md, alert: nil, name: nil, **options)
        @recording = recording
        @size = self.class.normalize_size(size)
        @alert = alert
        @name = self.class.normalize_name(name)
        @reload = RecordingStudioPublishable::Reload.parse_option(options.delete(:reload))
        @appearance = Appearance.from(options)
      end

      attr_reader :recording, :size, :alert, :appearance, :name, :reload

      def self.normalize_size(value)
        size = value.to_s.to_sym
        BUTTON_SIZES.include?(size) ? size : :md
      end

      def self.normalize_name(name)
        Presenter.normalize_name(name)
      end

      def self.wrapper_id(recording, name: nil)
        Presenter.wrapper_id(recording, name: name)
      end

      def presenter
        @presenter ||= Presenter.new(
          recording: recording,
          size: size,
          alert: alert,
          appearance: appearance,
          name: name,
          renderer: renderer_name,
          reload: reload,
          routes: helpers
        )
      end

      def renderer_name
        "dropdown"
      end

      def after_publish_after_reload
        helpers.publishable_after_publish_after_reload(recording)
      end

      def dropdown_kwargs
        {
          text: presenter.trigger_text,
          style: presenter.style,
          size: size,
          placement: (size.to_sym == :sm ? :bottom_left : :bottom_right),
          menu_class: ClassNames.merge(MENU_HOOK_CLASS, appearance.menu_class),
          menu_attributes: { id: presenter.menu_frame_id },
          trigger_attributes: trigger_attributes
        }
      end

      def menu_body
        tag.div(
          render(RowsComponent.new(presenter: presenter)),
          id: presenter.menu_body_id,
          class: presenter.target_classes(:menu_items)
        )
      end

      # Phone row for a collapsing button group. The wide control stays the dropdown.
      # The row opens the wide control's screen modals. It does not render them again.
      def menu_row
        row = presenter.for_phone_menu
        tag.div(class: row.target_classes(:phone_list)) do
          render(ListBodyComponent.new(presenter: row))
        end
      end

      def screen_modals
        modal_markup(presenter)
      end

      private

      def modal_markup(source)
        return unless RecordingStudioPublishable.configuration.screens_in_modal?

        safe_join(source.modal_screens.map { |screen| screen_modal_for(source, screen) })
      end

      def screen_modal_for(source, screen)
        render FlatPack::Modal::Component.new(
          id: source.modal_id_for(screen),
          title: RecordingStudioPublishable::Copy.t("jobs.#{screen}.title"),
          navigable: true,
          src: source.screen_path(screen)
        )
      end

      def trigger_attributes
        attributes = appearance.html_attributes.dup
        return attributes if appearance.button_class.blank?

        attributes[:class] = ClassNames.merge(attributes[:class], attributes["class"], appearance.button_class)
        attributes.delete("class")
        attributes
      end
    end
  end
end
