# frozen_string_literal: true

require_relative "saved_html/eligibility"
require_relative "saved_html/store"
require_relative "saved_html/rebuild"

module RecordingStudioPublishable
  # Stores the finished anonymous HTML of a live public page in
  # RecordingStudioCache. Artifacts is the wrong store: that public URL would
  # skip Publishable's visibility checks.
  module SavedHtml
    ENTRY = :publishable_saved_html
    REBUILD_KEY = "recording_studio_publishable.saved_html_rebuild"
    HTML_CONTENT_TYPE = "text/html; charset=utf-8"

    module_function

    def cache_available?
      defined?(RecordingStudioCache) && RecordingStudioCache.respond_to?(:write)
    end

    def serve(controller)
      return unless serve?(controller)

      html = read_for(controller)
      return if html.blank?

      controller.render html: html.html_safe, layout: false, content_type: HTML_CONTENT_TYPE
      true
    end

    def store_from(controller)
      return unless store?(controller)

      html = controller.response.body.to_s
      return if html.blank?

      write_for(controller, html)
    end

    def subscribe_lifecycle!
      return if @lifecycle_subscribed

      @lifecycle_subscribed = true
      LifecycleNotifications::EVENTS.each_value do |event_name|
        ActiveSupport::Notifications.subscribe(event_name) do |*args|
          payload = ActiveSupport::Notifications::Event.new(*args).payload
          recording = RecordingStudio::Recording.find_by(id: payload[:recording_id])
          RecordingStudioPublishable.rebuild_saved_html!(recording) if recording
        end
      end
    end

    def policy_for(recordable)
      return unless recordable.respond_to?(:publishable_saved_html)

      policy = recordable.publishable_saved_html
      return policy if policy.is_a?(SavedHtmlPolicy)
      return SavedHtmlPolicy.new if policy == true

      nil
    end
  end
end
