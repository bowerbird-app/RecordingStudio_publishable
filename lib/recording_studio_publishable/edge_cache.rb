# frozen_string_literal: true

module RecordingStudioPublishable
  # Publishable policy around RecordingStudioCache::EdgeCache. Header
  # formatting and post-commit purge dispatch stay in the cache gem.
  module EdgeCache
    PUBLISHABLE_TYPE = "RecordingStudioPublishable::Publishable"

    module_function

    def enabled?
      RecordingStudioCache.configuration.edge_cache.enabled?
    end

    def dispatch?
      RecordingStudioCache.configuration.edge_cache.dispatch?
    end

    def headers_for(policy:, recording:, extra_tags: nil)
      return {} unless enabled?
      return {} unless HttpCache.public_policy?(policy)

      RecordingStudioCache::EdgeCache.headers(
        recording: recording,
        tags: tags_for(policy, extra_tags),
        max_age: policy.max_age,
        s_maxage: policy.s_maxage,
        stale_while_revalidate: policy.stale_while_revalidate,
        public: true
      )
    end

    def purge(reason: nil, event: nil, **context)
      return unless dispatch?

      RecordingStudioCache::EdgeCache.purge(**resolve(**context), reason: reason, event: event)
    end

    def subscribe_lifecycle!
      return if @lifecycle_subscribed

      @lifecycle_subscribed = true
      LifecycleNotifications::EVENTS.each do |name, event_name|
        ActiveSupport::Notifications.subscribe(event_name) do |*args|
          next unless dispatch?

          payload = ActiveSupport::Notifications::Event.new(*args).payload
          recording = RecordingStudio::Recording.find_by(id: payload[:recording_id])
          purge(recording: recording, reason: name.to_s, event: event_name) if recording
        end
      end
    end

    def resolve(recording: nil, recording_id: nil, root_id: nil, public_path: nil, tags: nil)
      recording ||= find_recording!(recording_id)
      parent = parent_recording_for(recording)
      tagged = parent || recording

      {
        recording: tagged,
        recording_id: tagged&.id || recording_id,
        root_id: root_id.presence || tagged&.root_recording_id,
        public_path: public_path.presence || public_path_for(parent),
        tags: merge_tags(tags, recordable_tags(parent))
      }
    end

    def tags_for(policy, extra_tags)
      merge_tags(policy.cache_tags, extra_tags)
    end

    def parent_recording_for(recording)
      return if recording.nil?
      return recording.parent_recording if publishable_child?(recording)

      recording
    end

    def publishable_child?(recording)
      recording.respond_to?(:recordable_type) && recording.recordable_type.to_s == PUBLISHABLE_TYPE
    end

    def public_path_for(parent)
      return unless parent.respond_to?(:publishable_public_path)

      parent.publishable_public_path
    end

    def recordable_tags(parent)
      recordable = parent.recordable if parent.respond_to?(:recordable)
      return unless recordable.respond_to?(:publishable_edge_cache_tags)

      recordable.publishable_edge_cache_tags
    end

    def merge_tags(*groups)
      groups.flatten.compact.map { |tag| tag.to_s.strip }.reject(&:empty?).uniq
    end

    def find_recording!(recording_id)
      return if recording_id.blank?
      return unless defined?(RecordingStudio::Recording)

      recording = RecordingStudio::Recording.find_by(id: recording_id)
      raise ArgumentError, "publishable edge purge could not find recording #{recording_id.inspect}" if recording.nil?

      recording
    end
  end
end
