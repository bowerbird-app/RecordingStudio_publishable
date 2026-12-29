# frozen_string_literal: true

module RecordingStudioPublishable
  module SavedHtml
    module_function

    def serve?(controller)
      eligible?(controller) && !rebuilding?(controller)
    end

    def store?(controller)
      eligible?(controller) && successful_html?(controller)
    end

    def eligible?(controller)
      return false unless cache_available?
      return false if preview?(controller)
      return false unless html_request?(controller)
      return false unless live?(controller)
      return false unless anonymous?(controller)
      return false unless public_http_cache?(controller)

      policy_for(parent_recordable(controller)).present?
    end

    def preview?(controller)
      controller.instance_variable_get(:@publishable_preview) == true
    end

    def html_request?(controller)
      format = controller.request.format
      format.nil? || format.symbol == :html
    end

    def live?(controller)
      publishable = controller.instance_variable_get(:@publishable)
      publishable.respond_to?(:currently_published?) && publishable.currently_published?
    end

    def anonymous?(controller)
      return true if AnonymousShell.request?(controller)
      return false if current_actor.present?
      return false if signed_in?(controller)

      true
    end

    def current_actor
      return unless defined?(Current) && Current.respond_to?(:actor)

      Current.actor
    end

    def signed_in?(controller)
      controller.respond_to?(:user_signed_in?) && controller.user_signed_in?
    rescue StandardError
      false
    end

    def public_http_cache?(controller)
      HttpCache.public_policy?(HttpCache.fetch_policy(controller))
    end

    def successful_html?(controller)
      response = controller.response
      return false unless response.successful?
      return false if response.body.blank?

      media_type = response.media_type.to_s
      media_type.blank? || media_type == "text/html"
    end

    def rebuilding?(controller)
      controller.request.env[REBUILD_KEY] == true
    end

    def parent_recording(controller)
      controller.instance_variable_get(:@parent_recording)
    end

    def parent_recordable(controller)
      controller.instance_variable_get(:@parent_recordable)
    end
  end
end
