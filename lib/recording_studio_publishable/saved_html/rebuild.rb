# frozen_string_literal: true

module RecordingStudioPublishable
  module SavedHtml
    module_function

    def rebuild!(recording)
      recording = parent_recording_for(recording)
      return unless recording

      delete_for(recording)
      return unless rebuildable?(recording)

      html = render_anonymous_html(recording)
      write(recording, html) if html.present?
    end

    def rebuildable?(recording)
      return false unless cache_available?
      return false unless recording.currently_published?
      return false unless policy_for(recording.recordable)

      recording.publishable_public_path.present?
    end

    def render_anonymous_html(recording)
      path = recording.publishable_public_path
      return if path.blank?

      session = anonymous_session
      session.get(path, headers: rebuild_headers, env: { REBUILD_KEY => true })
      return unless session.response.successful?

      session.response.body.to_s.presence
    rescue StandardError
      nil
    end

    def anonymous_session
      session = ActionDispatch::Integration::Session.new(Rails.application)
      session.host! rebuild_host
      session
    end

    def rebuild_headers
      {
        "Accept" => "text/html",
        "User-Agent" => rebuild_user_agent
      }
    end

    def rebuild_host
      host = Rails.application.routes.default_url_options[:host]
      host.presence || "www.example.com"
    end

    def rebuild_user_agent
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 " \
        "(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    end

    def parent_recording_for(recording)
      return if recording.nil?
      return recording if recording_model?(recording)
      return recording.recording if recording.respond_to?(:recording)

      nil
    end

    def recording_model?(recording)
      defined?(RecordingStudio::Recording) && recording.is_a?(RecordingStudio::Recording)
    end
  end
end
