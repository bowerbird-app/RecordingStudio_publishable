# frozen_string_literal: true

require_relative "share_button"

module RecordingStudioPublishable
  class Configuration
    DEFAULT_PUBLIC_PATH = "/published/:uuid/:slug"
    PUBLIC_PATH_TOKENS = [":uuid", ":slug"].freeze
    PublicRenderer = Struct.new(:controller, :action, :layout, keyword_init: true) do
      def template_path
        controller_path = controller.to_s.underscore
        action_name = action.presence || :show
        "#{controller_path}/#{action_name}"
      end
    end

    attr_accessor :current_actor_resolver,
                  :management_authorizer,
                  :management_close_url_resolver,
                  :default_time_zone,
                  :canonical_redirect_status,
                  :quick_actions_button_class,
                  :quick_actions_menu_class,
                  :warnings_for
    attr_reader :public_path_configs, :public_renderer_configs, :quick_actions_states, :layout, :share_button,
                :screens_in_modal, :site_name, :default_social_image, :edge_cache_signed_in_shell,
                :viewer_hint_cookie_name, :viewer_fragment_providers, :viewer_reload_origin_checks

    def initialize
      @current_actor_resolver = method(:default_current_actor_resolver)
      @management_authorizer = method(:default_management_authorizer)
      @management_close_url_resolver = method(:default_management_close_url_resolver)
      @default_time_zone = default_rails_time_zone
      @layout = nil
      @canonical_redirect_status = :found
      @warnings_for = nil
      assign_view_defaults
      assign_route_defaults
      assign_edge_cache_shell_defaults
    end

    def edge_cache_signed_in_shell=(value)
      raise ArgumentError, "edge_cache_signed_in_shell must be true or false" unless [true, false].include?(value)

      @edge_cache_signed_in_shell = value
    end

    def edge_cache_signed_in_shell?
      @edge_cache_signed_in_shell == true
    end

    def viewer_hint_cookie_name=(value)
      name = value.to_s.strip
      raise ArgumentError, "viewer_hint_cookie_name must be a cookie name" if name.empty?
      raise ArgumentError, "viewer_hint_cookie_name must be a cookie name" unless name.match?(/\A[A-Za-z0-9_-]+\z/)

      @viewer_hint_cookie_name = name
    end

    def register_viewer_fragment(slot_name, callable = nil, &block)
      provider = callable || block
      raise ArgumentError, "viewer fragment provider must respond to call" unless provider.respond_to?(:call)

      name = slot_name.to_s.strip
      raise ArgumentError, "viewer fragment slot name must be present" if name.empty?

      viewer_fragment_providers[name] = provider
    end

    def register_viewer_reload_origin(callable = nil, name: nil, &block)
      check = callable || block
      raise ArgumentError, "viewer reload_origin check must respond to call" unless check.respond_to?(:call)

      viewer_reload_origin_checks[reload_origin_key(check, name)] = check
    end

    def layout=(value)
      @layout = RecordingStudio::Layout.accept(value)
    end

    def screens_in_modal=(value)
      raise ArgumentError, "screens_in_modal must be true or false" unless [true, false].include?(value)

      @screens_in_modal = value
    end

    def site_name=(value)
      raise ArgumentError, "site_name must be a string or nil" unless value.nil? || value.is_a?(String)

      @site_name = value&.strip.presence
    end

    def default_social_image=(value)
      unless value.nil? || value.is_a?(String) || value.respond_to?(:call)
        raise ArgumentError, "default_social_image must be a string, a callable, or nil"
      end

      @default_social_image = value.is_a?(String) ? value.strip.presence : value
    end

    def screens_in_modal?
      @screens_in_modal == true
    end

    def to_h
      core_settings.merge(quick_actions_settings, share_button_setting)
    end

    def quick_actions_settings
      {
        quick_actions_button_class: quick_actions_button_class,
        quick_actions_menu_class: quick_actions_menu_class,
        quick_actions_states: quick_actions_states.dup
      }
    end

    def merge!(hash)
      return unless hash.respond_to?(:each)

      hash.each do |key, value|
        setter = "#{key}="
        public_send(setter, value) if respond_to?(setter)
      end
    end

    def register_public_path(recordable_type, path: DEFAULT_PUBLIC_PATH)
      validated_path = validate_public_path_template!(path)
      public_path_configs[normalize_recordable_type(recordable_type)] = validated_path
    end

    def public_path_for(recordable_type)
      public_path_configs[normalize_recordable_type(recordable_type)] || DEFAULT_PUBLIC_PATH
    end

    def register_public_renderer(recordable_type, controller: nil, action: nil, layout: nil, path: nil)
      normalized_type = normalize_recordable_type(recordable_type)
      default_renderer = default_public_renderer_for(normalized_type)

      register_public_path(normalized_type, path: path) if path.present?

      public_renderer_configs[normalized_type] = PublicRenderer.new(
        controller: controller.presence || default_renderer.controller,
        action: action.presence || default_renderer.action,
        layout: layout
      )
    end

    def public_renderer_for(recordable_type)
      normalized_type = normalize_recordable_type(recordable_type)
      public_renderer_configs[normalized_type] || default_public_renderer_for(normalized_type)
    end

    def public_controller_for(recordable_type)
      public_renderer_for(recordable_type).controller
    end

    def public_action_for(recordable_type)
      public_renderer_for(recordable_type).action || :show
    end

    def public_layout_for(recordable_type)
      public_renderer_for(recordable_type).layout
    end

    def share_button=(value)
      @share_button = ShareButton.parse(value).freeze
    end

    def quick_actions_states=(value)
      @quick_actions_states = QuickActions::StateOverrides.normalize(value)
    end

    def quick_actions_state(name)
      quick_actions_states[name.to_sym] || {}
    end

    def schedule_enabled_for(recordable_type)
      options = publishable_capability_options(recordable_type)
      return options[:schedule] != false if options.key?(:schedule)

      true
    rescue StandardError
      true
    end

    def seo_enabled_for(recordable_type)
      options = publishable_capability_options(recordable_type)
      return options[:seo] != false if options.key?(:seo)

      true
    rescue StandardError
      true
    end

    def public_template_for(recordable_type)
      public_renderer_for(recordable_type).template_path
    end

    def authorize_management?(recording:, actor:, controller: nil)
      resolve_callable(
        management_authorizer,
        recording: recording,
        actor: actor,
        controller: controller
      )
    end

    def authorize_preview?(recording:, actor:, controller: nil)
      actor ||= actor_for(controller: controller)
      return false unless actor.present? && recording.present?

      if defined?(RecordingStudioAccessible) && RecordingStudioAccessible.respond_to?(:authorized?)
        return RecordingStudioAccessible.authorized?(actor: actor, recording: recording, role: :view)
      end

      authorize_management?(recording: recording, actor: actor, controller: controller)
    rescue StandardError
      false
    end

    def actor_for(controller: nil)
      resolve_callable(current_actor_resolver, controller: controller)
    end

    def collect_warnings(recording:, action:)
      return [] unless warnings_for.respond_to?(:call)

      raw = resolve_callable(warnings_for, recording: recording, action: action.to_s)
      normalize_warnings(raw)
    rescue StandardError
      []
    end

    def management_close_url_for(controller:, recording: nil)
      resolver = management_close_url_resolver
      resolved = if resolver.respond_to?(:call)
                   resolve_callable(resolver, controller: controller, recording: recording)
                 else
                   resolver
                 end

      resolved.presence || default_management_close_url(controller)
    rescue StandardError
      default_management_close_url(controller)
    end

    private

    def assign_view_defaults
      assign_quick_actions_defaults
      @share_button = {}.freeze
      @screens_in_modal = false
      @site_name = nil
      @default_social_image = nil
    end

    def assign_quick_actions_defaults
      @quick_actions_button_class = nil
      @quick_actions_menu_class = nil
      @quick_actions_states = {}
    end

    def core_settings
      {
        default_time_zone: default_time_zone,
        layout: layout,
        canonical_redirect_status: canonical_redirect_status,
        site_name: site_name,
        default_social_image: default_social_image,
        management_close_url_resolver: management_close_url_resolver.class.name,
        public_path_configs: public_path_configs.dup,
        public_renderer_configs: public_renderer_configs.transform_values(&:to_h)
      }.merge(edge_cache_shell_settings)
    end

    def assign_route_defaults
      @public_path_configs = {}
      @public_renderer_configs = {}
    end

    def edge_cache_shell_settings
      {
        edge_cache_signed_in_shell: edge_cache_signed_in_shell,
        viewer_hint_cookie_name: viewer_hint_cookie_name
      }
    end

    def assign_edge_cache_shell_defaults
      @edge_cache_signed_in_shell = false
      @viewer_hint_cookie_name = "rs_signed_in"
      @viewer_fragment_providers = {}
      @viewer_reload_origin_checks = {}
    end

    def share_button_setting
      { share_button: share_button.dup }
    end

    def default_current_actor_resolver(controller: nil)
      return if controller.respond_to?(:request) && AnonymousShell.active?(controller.request)

      recording_studio_actor = resolve_recording_studio_actor
      return recording_studio_actor if recording_studio_actor.present?
      return unless controller.respond_to?(:current_user, true)

      controller.send(:current_user)
    rescue StandardError
      nil
    end

    def default_management_authorizer(recording:, actor:, controller: nil)
      actor ||= actor_for(controller: controller)
      return false unless actor.present? && recording.present?

      if defined?(RecordingStudioAccessible) && RecordingStudioAccessible.respond_to?(:authorized?)
        return RecordingStudioAccessible.authorized?(actor: actor, recording: recording, role: :edit)
      end

      false
    rescue StandardError
      false
    end

    def default_management_close_url_resolver(controller:, recording: nil)
      _ = recording
      default_management_close_url(controller)
    end

    def default_management_close_url(controller)
      return "/" unless controller
      return "/" unless controller.respond_to?(:main_app)
      return "/" unless controller.main_app.respond_to?(:root_path)

      controller.main_app.root_path
    rescue StandardError
      "/"
    end

    def default_rails_time_zone
      return time_zone_from_active_support if time_zone_from_active_support.present?
      return time_zone_from_rails_config if time_zone_from_rails_config.present?

      "UTC"
    rescue StandardError
      "UTC"
    end

    def time_zone_from_active_support
      return unless Time.respond_to?(:zone) && Time.zone.respond_to?(:name)

      Time.zone.name
    end

    def time_zone_from_rails_config
      return unless defined?(Rails)

      config = Rails.application&.config
      return unless config.respond_to?(:time_zone)

      config.time_zone
    end

    def normalize_recordable_type(recordable_type)
      recordable_type.is_a?(Class) ? recordable_type.name : recordable_type.to_s
    end

    def publishable_capability_options(recordable_type)
      return {} unless defined?(RecordingStudio) && RecordingStudio.respond_to?(:capability_options)

      RecordingStudio.capability_options(:publishable, for: recordable_type).to_h.symbolize_keys
    rescue StandardError
      {}
    end

    def validate_public_path_template!(path)
      template = path.to_s
      raise ArgumentError, "public path must start with '/'" unless template.start_with?("/")

      tokens = template.scan(/:[A-Za-z_][A-Za-z0-9_]*/)
      unknown_tokens = tokens - PUBLIC_PATH_TOKENS
      if unknown_tokens.any?
        raise ArgumentError, "public path contains unsupported tokens: #{unknown_tokens.join(', ')}"
      end

      raise ArgumentError, "public path must include :uuid" unless tokens.include?(":uuid")

      template
    end

    def default_public_renderer_for(recordable_type)
      demodulized = normalize_recordable_type(recordable_type).demodulize
      sanitized = demodulized.to_s.gsub(/[^A-Za-z0-9_]/, "")

      PublicRenderer.new(
        controller: sanitized.underscore.pluralize,
        action: :show,
        layout: nil
      )
    end

    def normalize_warnings(raw)
      return [] if raw.nil?
      return [] unless raw.is_a?(Array) || raw.is_a?(String)

      Array(raw).filter_map do |item|
        text = item.to_s.strip
        text unless text.empty?
      end.freeze
    end

    def reload_origin_key(check, name)
      named = name.to_s.strip
      return named if named.present?

      location = check.source_location if check.respond_to?(:source_location)
      return location.join(":") if location

      check.object_id.to_s
    end

    def resolve_callable(callable, **kwargs)
      return unless callable

      parameters = callable.parameters
      return callable.call(**kwargs) if parameters.any? { |type, _| type == :keyrest }

      supported = parameters.filter_map { |type, name| name if %i[key keyreq].include?(type) }
      callable.call(**kwargs.slice(*supported))
    end

    def resolve_recording_studio_actor
      return unless defined?(RecordingStudio) && RecordingStudio.respond_to?(:configuration)

      actor_resolver = RecordingStudio.configuration.respond_to?(:actor) ? RecordingStudio.configuration.actor : nil
      return actor_resolver unless actor_resolver.respond_to?(:call)

      actor_resolver.call
    rescue StandardError
      nil
    end
  end
end
