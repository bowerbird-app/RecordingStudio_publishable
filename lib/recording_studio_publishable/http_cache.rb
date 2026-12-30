# frozen_string_literal: true

require_relative "http_cache/validator"
require_relative "http_cache/commit"

module RecordingStudioPublishable
  # Applies a recordable's HttpCachePolicy on the outer public response.
  # The inner controller renders into a throwaway response, so its headers
  # never reach the client. Freshness runs only after the page is live.
  module HttpCache
    ENV_KEY = "recording_studio_publishable.http_cache"
    PRIVATE_CACHE_CONTROL = "private, no-store"

    module_function

    def apply(controller, preview:)
      if preview || !live?(controller) || AnonymousShell.bypass_cache?(controller)
        deny!(controller)
        return
      end

      cache_live_page(controller)
    end

    def deny!(controller)
      private_no_store!(controller.response)
      remember!(controller.request, public: false, cache_control: PRIVATE_CACHE_CONTROL)
    end

    def public_decision?(controller)
      return false unless controller.respond_to?(:request)

      decision = decision_for(controller.request)
      decision.is_a?(Hash) && decision[:public] == true
    end

    def reapply(controller)
      decision = decision_for(controller.request)
      return if decision.blank?

      if decision[:public]
        write_public!(controller.response, decision)
        HttpCache.skip_session!(controller.request)
      else
        private_no_store!(controller.response)
      end
    end

    def private_no_store!(response)
      response.set_header("Cache-Control", PRIVATE_CACHE_CONTROL)
      response.delete_header("Cache-Tag") if response.respond_to?(:delete_header)
      return unless RecordingStudioCache.configuration.edge_cache.enabled?

      response.delete_header("ETag") if response.respond_to?(:delete_header)
    end

    def skip_session!(request)
      options = request.session_options if request.respond_to?(:session_options)
      options[:skip] = true if options
    end
  end
end

require_relative "http_cache/live_page"
require_relative "http_cache/viewer"
require_relative "http_cache/security"
