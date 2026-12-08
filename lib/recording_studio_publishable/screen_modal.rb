# frozen_string_literal: true

module RecordingStudioPublishable
  # Ids for the Schedule, SEO, and Social modals that a publish control renders.
  # A frame request names one of those ids. Anything else stays a full page.
  module ScreenModal
    SCREENS = %w[schedule search social].freeze
    RENDERERS = %w[dropdown list].freeze

    module_function

    def modal_id(wrapper_id:, renderer:, screen:)
      "#{wrapper_id}-#{renderer}-#{screen}"
    end

    def from_frame(frame_id, screen:)
      return unless RecordingStudioPublishable.configuration.screens_in_modal?

      screen_name = screen.to_s
      return unless SCREENS.include?(screen_name)

      value = frame_id.to_s
      return unless value.end_with?("-#{screen_name}-screen")

      modal_id = value.delete_suffix("-screen")
      return unless modal_id.match?(frame_pattern(screen_name))

      modal_id
    end

    def frame_pattern(screen_name)
      /\Apublishable_quick_actions_.+-(?:#{RENDERERS.join('|')})-#{screen_name}\z/
    end
  end
end
