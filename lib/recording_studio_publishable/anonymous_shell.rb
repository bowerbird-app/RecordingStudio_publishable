# frozen_string_literal: true

module RecordingStudioPublishable
  # Phase 2 opt-in: a public GET/HEAD may render the canonical anonymous HTML
  # shell even when the browser sends session or remember cookies.
  module AnonymousShell
    ORIGIN_PARAM = "_origin"
    LOCALE_COOKIE = "recording_studio_locale"
    ENV_KEY = "recording_studio_publishable.anonymous_shell"

    module_function

    def enabled?
      RecordingStudioPublishable.configuration.edge_cache_signed_in_shell?
    end

    def active?(request)
      return false unless request.respond_to?(:env)

      request.env[ENV_KEY] == true
    end

    def request?(controller)
      return false unless enabled?
      return false unless controller.respond_to?(:request)

      request = controller.request
      return false unless get_or_head?(request)
      return false if origin_bypass?(request)
      return false if locale_cookie?(request)

      true
    end

    def bypass_cache?(controller)
      return false unless enabled?
      return false unless controller.respond_to?(:request)

      request = controller.request
      return true unless get_or_head?(request)
      return true if origin_bypass?(request)
      return true if locale_cookie?(request)

      false
    end

    def origin_bypass?(request)
      query_value(request, ORIGIN_PARAM) == "1"
    end

    def locale_cookie?(request)
      cookie_value(request, LOCALE_COOKIE).present?
    end

    def get_or_head?(request)
      return false unless request.respond_to?(:get?) && request.respond_to?(:head?)

      request.get? || request.head?
    end

    def mark!(controller)
      active = request?(controller)
      controller.instance_variable_set(:@publishable_anonymous_shell, active)
      write_env!(controller, active)
      active
    end

    def marked?(controller)
      controller.instance_variable_get(:@publishable_anonymous_shell) == true
    end

    def apply_to_inner!(controller)
      return unless controller.respond_to?(:request) && active?(controller.request)

      hide_inner_viewer!(controller)
      mask_flash!(controller)
      clear_current_actor
    end

    def reassert_anonymous_actor!(request)
      return unless active?(request)

      clear_current_actor
    end

    def mask_flash!(controller)
      empty_flash = ActionDispatch::Flash::FlashHash.new
      controller.define_singleton_method(:flash) { empty_flash }
    end

    def clear_current_actor
      return unless defined?(Current) && Current.respond_to?(:actor=)

      Current.actor = nil
    end

    def query_value(request, name)
      params = request.query_parameters if request.respond_to?(:query_parameters)
      return params[name].to_s if params.respond_to?(:[])

      request.params[name].to_s if request.respond_to?(:params)
    end

    def cookie_value(request, name)
      cookies = request.cookies if request.respond_to?(:cookies)
      return cookies[name] if cookies.respond_to?(:[])

      nil
    end

    def write_env!(controller, active)
      request = controller.request if controller.respond_to?(:request)
      return unless request.respond_to?(:env)

      request.env[ENV_KEY] = active
    end

    def hide_inner_viewer!(controller)
      controller.define_singleton_method(:publishable_anonymous_shell?) { true }
      controller.define_singleton_method(:publishable_edge_cache_shell?) { true }
      controller.define_singleton_method(:current_user) { nil } if controller.respond_to?(:current_user, true)
      controller.define_singleton_method(:user_signed_in?) { false }
    end
  end
end
