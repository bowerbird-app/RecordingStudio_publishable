# frozen_string_literal: true

module RecordingStudioPublishable
  class Defaults
    KEYS = %i[title description image site_name].freeze

    def self.validate!(options)
      hash = options.to_h.symbolize_keys
      return unless hash.key?(:defaults)

      parse!(hash[:defaults])
    end

    def self.for(recordable_type)
      return new({}) if recordable_type.blank?

      parse!(capability_options(recordable_type)[:defaults])
    rescue StandardError
      new({})
    end

    def self.parse!(raw)
      return new({}) if raw.nil?
      raise ArgumentError, "defaults must be a hash" unless raw.is_a?(Hash)

      entries = raw.to_h.symbolize_keys
      unknown = entries.keys - KEYS
      raise ArgumentError, "defaults has unknown keys: #{unknown.join(', ')}" if unknown.any?

      entries.each { |key, value| check_value!(key, value) }
      new(entries)
    end

    def self.check_value!(key, value)
      return if value.nil? || value.is_a?(String) || value.respond_to?(:call)

      raise ArgumentError, "defaults #{key} must be a string or a callable"
    end

    def self.resolve(value, recording)
      return if value.nil?

      resolved = value.respond_to?(:call) ? invoke(value, recording) : value
      return unless resolved.is_a?(String)

      resolved.strip.presence
    end

    def self.invoke(callable, recording)
      call_recording(callable, recording)
    rescue StandardError => e
      log_invoke(e)
      nil
    end

    def self.call_recording(callable, recording)
      parameters = callable.parameters
      return callable.call(recording: recording) if keyword_recording?(parameters)
      return callable.call(recording) if parameters.any? { |type, _| %i[req opt rest].include?(type) }

      callable.call
    end

    def self.keyword_recording?(parameters)
      parameters.any? { |type, name| %i[key keyreq].include?(type) && name == :recording } ||
        parameters.any? { |type, _| type == :keyrest }
    end

    def self.capability_options(recordable_type)
      return {} unless defined?(RecordingStudio) && RecordingStudio.respond_to?(:capability_options)

      RecordingStudio.capability_options(:publishable, for: recordable_type).to_h.symbolize_keys
    rescue StandardError
      {}
    end

    def self.log_invoke(error)
      return unless defined?(Rails) && Rails.respond_to?(:logger) && Rails.logger

      Rails.logger.error("[RecordingStudioPublishable::Defaults] #{error.class}: #{error.message}")
    end

    def initialize(entries)
      @entries = entries
    end

    def read(key, recording:, live:)
      return unless live

      self.class.resolve(@entries[key], recording)
    end

    private_class_method :check_value!, :call_recording, :keyword_recording?, :capability_options, :log_invoke
  end
end
