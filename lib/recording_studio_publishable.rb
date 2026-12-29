# frozen_string_literal: true

require "recording_studio"
require "recording_studio_cache"
require "recording_studio_publishable/version"
require "recording_studio_publishable/copy"
require "recording_studio_publishable/publish_jobs"
require "recording_studio_publishable/screen_modal"
require "recording_studio_publishable/page_link"
require "recording_studio_publishable/lifecycle_notifications"
require "recording_studio_publishable/window_transition_job"
require "recording_studio_publishable/class_names"
require "recording_studio_publishable/quick_actions/state_overrides"
require "recording_studio_publishable/configuration"
require "recording_studio_publishable/share_button_url"
require "recording_studio_publishable/share_destinations"
require "recording_studio_publishable/description"
require "recording_studio_publishable/defaults"
require "recording_studio_publishable/head_tags"
require "recording_studio_publishable/metadata"
require "recording_studio_publishable/share_preview"
require "recording_studio_publishable/share_sheet"
require "recording_studio_publishable/http_cache_policy"
require "recording_studio_publishable/http_cache"
require "recording_studio_publishable/anonymous_shell"
require "recording_studio_publishable/viewer_payload"
require "recording_studio_publishable/viewer_cache_headers"
require "recording_studio_publishable/edge_cache"
require "recording_studio_publishable/edge_cache_hard_delete"
require "recording_studio_publishable/saved_html_policy"
require "recording_studio_publishable/saved_html"
require "recording_studio_publishable/saved_html_rebuild_job"
require "recording_studio_publishable/routing"
require "recording_studio_publishable/public_read"
require "recording_studio_publishable/reads"
require "recording_studio_publishable/recording_extensions"
require "recording_studio_publishable/actor_resolver"
require "recording_studio_publishable/recordable_types_service"
require "recording_studio_publishable/publish_gate"
require "recording_studio_publishable/after_publish"
require "recording_studio_publishable/reload"
require "recording_studio_publishable/services/publishables/ensure_child"
require "recording_studio_publishable/services/publishables/update"
require "recording_studio_publishable/services/publishables/transition"
require "recording_studio_publishable/services/publishables/resolve"
require "recording_studio_publishable/api"
require "recording_studio_publishable/engine"
require "recording_studio/capabilities/publishable"

module RecordingStudioPublishable
  class << self
    def install_recording_capabilities!
      return unless defined?(RecordingStudio::Recording)

      RecordingStudio.apply_capabilities!
    end

    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield(configuration) if block_given?
    end

    def reset_configuration!
      @configuration = Configuration.new
    end

    def warnings_for(recording:, action:)
      configuration.collect_warnings(recording: recording, action: action)
    end

    def subscribe(name, &)
      LifecycleNotifications.subscribe(name, &)
    end

    def rebuild_saved_html!(recording)
      SavedHtml.delete_for(recording)
      return unless SavedHtml.cache_available?

      parent = SavedHtml.parent_recording_for(recording)
      return unless parent

      SavedHtmlRebuildJob.perform_later(parent.id.to_s)
    end

    def purge_edge_cache!(...)
      EdgeCache.purge(...)
    end

    def register_viewer_fragment(...)
      configuration.register_viewer_fragment(...)
    end

    def register_viewer_reload_origin(...)
      configuration.register_viewer_reload_origin(...)
    end
  end
end

RecordingStudioPublishable.install_recording_capabilities!
