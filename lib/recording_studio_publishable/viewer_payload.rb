# frozen_string_literal: true

module RecordingStudioPublishable
  # JSON body for GET /publishable_viewer/:uuid. Downstream gems register
  # fragment providers and reload_origin checks on the configuration.
  module ViewerPayload
    SIGNED_OUT = {
      "signed_in" => false,
      "csrf_token" => nil,
      "reload_origin" => false,
      "fragments" => {}
    }.freeze

    module_function

    def build(controller:, publishable_recording:)
      actor = actor_for(controller)
      return SIGNED_OUT.dup unless signed_in?(controller, actor)

      parent = publishable_recording.parent_recording
      {
        "signed_in" => true,
        "csrf_token" => csrf_token_for(controller),
        "reload_origin" => reload_origin?(controller, parent, actor),
        "fragments" => fragments_for(controller, parent, actor)
      }
    end

    def actor_for(controller)
      RecordingStudioPublishable.configuration.actor_for(controller: controller)
    end

    def signed_in?(controller, actor)
      return true if actor.present?
      return false unless controller.respond_to?(:user_signed_in?)

      controller.user_signed_in? == true
    end

    def csrf_token_for(controller)
      return unless controller.respond_to?(:form_authenticity_token, true)

      controller.send(:form_authenticity_token)
    end

    def reload_origin?(controller, recording, actor)
      RecordingStudioPublishable.configuration.viewer_reload_origin_checks.any? do |check|
        resolve_callable(check, controller: controller, recording: recording, actor: actor) == true
      end
    end

    def fragments_for(controller, recording, actor)
      providers = RecordingStudioPublishable.configuration.viewer_fragment_providers
      providers.each_with_object({}) do |(slot, provider), fragments|
        html = resolve_callable(provider, controller: controller, recording: recording, actor: actor)
        next if html.nil?

        fragments[slot] = html.to_s
      end
    end

    def resolve_callable(callable, **kwargs)
      parameters = callable.parameters
      return callable.call(**kwargs) if parameters.any? { |type, _| type == :keyrest }

      supported = parameters.filter_map { |type, name| name if %i[key keyreq].include?(type) }
      callable.call(**kwargs.slice(*supported))
    end
  end
end
