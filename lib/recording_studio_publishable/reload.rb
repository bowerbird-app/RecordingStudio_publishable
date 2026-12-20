# frozen_string_literal: true

module RecordingStudioPublishable
  # Per-type and per-request flag for reloading the host page after a publish
  # transition or a modal save. Off unless the type or the control asks for it.
  module Reload
    TRUE_PARAMS = [true, "1", "true"].freeze
    FALSE_PARAMS = [false, nil, "0", "false", ""].freeze

    module_function

    def validate!(options)
      hash = options.to_h.symbolize_keys
      return unless hash.key?(:reload)

      parse_option(hash[:reload])
    end

    def enabled_for?(recordable_type)
      parse_option(capability_options(recordable_type)[:reload]) == true
    rescue StandardError
      false
    end

    def requested?(params, recordable_type)
      hash = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
      hash = hash.symbolize_keys
      return parse_param(hash[:reload]) if hash.key?(:reload)

      enabled_for?(recordable_type)
    rescue ArgumentError
      enabled_for?(recordable_type)
    end

    def parse_option(value)
      return if value.nil?
      return value if [true, false].include?(value)

      raise ArgumentError, "reload must be true or false"
    end

    def parse_param(value)
      return true if TRUE_PARAMS.include?(value) || TRUE_PARAMS.include?(value.to_s)
      return false if FALSE_PARAMS.include?(value) || FALSE_PARAMS.include?(value.to_s)

      raise ArgumentError, "reload must be true or false"
    end

    def capability_options(recordable_type)
      return {} unless defined?(RecordingStudio) && RecordingStudio.respond_to?(:capability_options)

      RecordingStudio.capability_options(:publishable, for: recordable_type).to_h.symbolize_keys
    rescue StandardError
      {}
    end
    private_class_method :capability_options
  end
end
