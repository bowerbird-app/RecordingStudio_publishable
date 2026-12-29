# frozen_string_literal: true

module RecordingStudioPublishable
  # Stamps private viewer headers on the response that leaves the app,
  # including a 500 rendered by ShowExceptions after the controller raises.
  class ViewerCacheHeaders
    PATH_TOKEN = "/publishable_viewer/"

    def initialize(app)
      @app = app
    end

    def call(env)
      status, headers, body = @app.call(env)
      return [status, headers, body] unless viewer_path?(env)

      headers = Rack::Headers[headers] if defined?(Rack::Headers)
      headers["Cache-Control"] = HttpCache::PRIVATE_CACHE_CONTROL
      headers["Vary"] = vary_with_cookie(headers["Vary"])
      [status, headers, body]
    end

    private

    def viewer_path?(env)
      env["PATH_INFO"].to_s.include?(PATH_TOKEN)
    end

    def vary_with_cookie(existing)
      parts = existing.to_s.split(",").map(&:strip).reject(&:empty?)
      parts << "Cookie" unless parts.any? { |part| part.casecmp("Cookie").zero? }
      parts.join(", ")
    end
  end
end
