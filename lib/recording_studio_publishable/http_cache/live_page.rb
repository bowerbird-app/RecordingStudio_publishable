# frozen_string_literal: true

module RecordingStudioPublishable
  module HttpCache
    def public_policy?(policy)
      policy.respond_to?(:public?) && policy.public?
    end
    module_function :public_policy?

    class << self
      private

      def cache_live_page(controller)
        publishable = controller.instance_variable_get(:@publishable)
        return unless live_publishable?(publishable)

        policy = fetch_policy(controller)
        return note_private(controller) unless public_policy?(policy)

        send_not_modified(controller, policy, publishable)
      end

      def note_private(controller)
        deny!(controller)
        nil
      end

      def send_not_modified(controller, policy, publishable)
        validator = Validator.for(policy, publishable)
        decision = remember_public(controller, policy, validator)
        return unless Validator.fresh?(controller.request, validator)

        controller.head :not_modified
        write_public!(controller.response, decision)
        :not_modified
      end

      def remember_public(controller, policy, validator)
        controller.instance_variable_set(:@publishable_http_cache, policy)
        decision = drop_nonce_content_security_policy!(controller, public_decision(policy, validator, controller))
        remember!(controller.request, **decision)
        write_public!(controller.response, decision)
        skip_session!(controller.request)
        decision
      end

      def live?(controller)
        live_publishable?(controller.instance_variable_get(:@publishable))
      end

      def live_publishable?(publishable)
        publishable.respond_to?(:currently_published?) && publishable.currently_published?
      end

      def policy_for(recordable, request)
        return unless recordable.respond_to?(:publishable_http_cache)

        recordable.publishable_http_cache(request)
      end

      def public_decision(policy, validator, controller)
        decision = {
          public: true,
          cache_control: policy.cache_control,
          vary: policy.vary_header,
          etag: %("#{validator}")
        }
        merge_edge_headers(decision, policy, controller)
      end

      def merge_edge_headers(decision, policy, controller)
        headers = EdgeCache.headers_for(
          policy: policy,
          recording: edge_recording_for(controller),
          extra_tags: edge_extra_tags_for(controller)
        )
        return decision if headers.empty?

        decision.merge(
          cache_control: headers.fetch("Cache-Control"),
          cache_tag: headers.fetch("Cache-Tag")
        )
      end

      def edge_recording_for(controller)
        controller.instance_variable_get(:@parent_recording) ||
          controller.instance_variable_get(:@publishable_recording)
      end

      def edge_extra_tags_for(controller)
        recordable = controller.instance_variable_get(:@parent_recordable)
        return unless recordable.respond_to?(:publishable_edge_cache_tags)

        recordable.publishable_edge_cache_tags
      end

      def write_public!(response, decision)
        response.set_header("Cache-Control", decision[:cache_control])
        response.set_header("Vary", decision[:vary])
        response.set_header("ETag", decision[:etag])
        write_cache_tag!(response, decision[:cache_tag])
      end

      def write_cache_tag!(response, cache_tag)
        if cache_tag.present?
          response.set_header("Cache-Tag", cache_tag)
        elsif response.respond_to?(:delete_header)
          response.delete_header("Cache-Tag")
        end
      end

      def remember!(request, **decision)
        return unless request.respond_to?(:env)

        request.env[ENV_KEY] = decision
      end

      def decision_for(request)
        return unless request.respond_to?(:env)

        request.env[ENV_KEY]
      end

      def skip_session!(request)
        options = request.session_options if request.respond_to?(:session_options)
        options[:skip] = true if options
      end
    end
  end
end
