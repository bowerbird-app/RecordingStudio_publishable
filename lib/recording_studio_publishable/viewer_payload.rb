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
      return true if locale_mismatch?(controller, actor)

      RecordingStudioPublishable.configuration.viewer_reload_origin_checks.each_value.any? do |check|
        resolve_callable(check, controller: controller, recording: recording, actor: actor) == true
      end
    end

    def locale_mismatch?(controller, actor)
      request = controller.request if controller.respond_to?(:request)
      return false unless request
      return false if AnonymousShell.locale_cookie?(request)

      profile = profile_locale_for(actor)
      return false if profile.blank?

      profile.to_s != shell_locale_for(request).to_s
    end

    def profile_locale_for(actor)
      return actor.locale if actor.respond_to?(:locale) && actor.locale.present?

      profile_locale_from_users_gem(actor)
    end

    def profile_locale_from_users_gem(actor)
      return unless defined?(RecordingStudioUser) && RecordingStudioUser.respond_to?(:profile_for)

      profile = RecordingStudioUser.profile_for(actor)
      extras = profile.additional_profile_attributes if profile.respond_to?(:additional_profile_attributes)
      extras["locale"] if extras.respond_to?(:[])
    end

    def shell_locale_for(request)
      return I18n.default_locale if AnonymousShell.enabled?
      return I18n.default_locale unless defined?(RecordingStudioInternationalization::Resolver)

      anonymous_internationalization_locale(request)
    end

    def anonymous_internationalization_locale(request)
      configuration = RecordingStudioInternationalization.configuration
      resolver = anonymous_locale_resolver(configuration)
      resolver.resolve(anonymous_locale_signals(configuration, request)).locale.code
    end

    def anonymous_locale_resolver(configuration)
      RecordingStudioInternationalization::Resolver.new(
        manifest: configuration.available_locales,
        countries: configuration.country_locales,
        default_locale: I18n.default_locale
      )
    end

    def anonymous_locale_signals(configuration, request)
      RecordingStudioInternationalization::Signals.new(
        explicit: nil,
        profile: nil,
        stored: nil,
        accept_language: request.headers["Accept-Language"],
        country: configuration.country_for(request)
      )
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
