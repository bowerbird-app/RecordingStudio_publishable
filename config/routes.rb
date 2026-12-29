# frozen_string_literal: true

RecordingStudioPublishable::Engine.routes.draw do
  get "/recordings/:recording_id/publishable/edit", to: "publishables#edit", as: :edit_recording_publishable
  get "/recordings/:recording_id/publishable/schedule",
      to: "publishables#schedule",
      as: :schedule_recording_publishable
  get "/recordings/:recording_id/publishable/search", to: "publishables#search", as: :search_recording_publishable
  get "/recordings/:recording_id/publishable/social", to: "publishables#social", as: :social_recording_publishable
  get "/recordings/:recording_id/publishable/preview", to: "publishables#preview", as: :preview_recording_publishable
  get "/recordings/:recording_id/publishable/success", to: "publishables#success", as: :publishable_success
  patch "/recordings/:recording_id/publishable", to: "publishables#update", as: :publishable
  patch "/recordings/:recording_id/publishable/:transition", to: "publishables#transition",
                                                             as: :transition_recording_publishable
  get "/published/:uuid/:slug", to: "published#show", as: :publication
  get "/publishable_viewer/:uuid", to: "publishable_viewers#show", as: :publishable_viewer

  # Load configured recordable classes so Publishable `.to` options register
  # custom public paths before we materialize routes.
  RecordingStudio::RecordableTypesService.filtered_types

  RecordingStudioPublishable.configuration.public_path_configs.each do |recordable_type, path_template|
    next if path_template == RecordingStudioPublishable::Configuration::DEFAULT_PUBLIC_PATH

    get path_template, to: "published#show", defaults: { parent_recordable_type: recordable_type }
  end
end
