# frozen_string_literal: true

# Dummy boots Trashable in query-only mode. These helpers load the capability
# so edge-cache tests can call recording_studio_trashable_trash!.
module TrashableFlow
  module_function

  def install!
    require "recording_studio_trashable"
    enable_on!(Article)
    enable_on!(Page)
    unless instance_variable_defined?(:@previous_allow_unconfigured_authorization)
      @previous_allow_unconfigured_authorization =
        RecordingStudioTrashable.configuration.allow_unconfigured_authorization
    end
    RecordingStudioTrashable.configuration.allow_unconfigured_authorization = true
    RecordingStudio.apply_capabilities!
    RecordingStudio::Engine.apply_model_extensions! if defined?(RecordingStudio::Engine)
  end

  def restore!
    return unless defined?(RecordingStudioTrashable)
    return unless instance_variable_defined?(:@previous_allow_unconfigured_authorization)

    RecordingStudioTrashable.configuration.allow_unconfigured_authorization =
      @previous_allow_unconfigured_authorization
    remove_instance_variable(:@previous_allow_unconfigured_authorization)
  end

  def enable_on!(model)
    return if RecordingStudio.capability_enabled?(:trashable, for: model)

    model.include RecordingStudio::Capabilities::Trashable.to
  end

  def trash!(recording, actor: nil)
    install!
    recording.recording_studio_trashable_trash!(actor: actor)
  end
end
