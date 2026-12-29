# frozen_string_literal: true

module RecordingStudioPublishable
  # Hard delete removes the publishable child recording. Publishable rows are
  # immutable, so `Publishable#destroy` raises and never runs callbacks.
  # Recording Studio also keeps child recordings on `dependent: :restrict_with_error`,
  # so a parent `destroy!` fails until the publishable child is destroyed first.
  # Trashable purge calls `recording.destroy!` on that child and leaves the
  # Publishable row in place. Capture the public path while the child still
  # exists, then hand it to EdgeCache. RecordingStudioCache Purge waits for
  # commit and drops the payload on rollback.
  module EdgeCacheHardDelete
    REMEMBERED_KEY = :@publishable_edge_cache_hard_delete

    module_function

    def remember_from_recording(recording)
      return unless EdgeCache.dispatch?
      return unless publishable_recording?(recording)

      remember(recording)
    end

    def purge_remembered(owner)
      remembered = owner.instance_variable_get(REMEMBERED_KEY)
      return if remembered.blank?

      owner.remove_instance_variable(REMEMBERED_KEY)
      dispatch_purge(remembered)
    end

    def remember(recording)
      current = current_recording(recording)
      publishable = current_publishable(current)
      return if publishable.nil?
      return unless publishable.published_state?

      context = purge_context_for(current)
      return if context.nil?

      recording.instance_variable_set(REMEMBERED_KEY, context)
    end
    private_class_method :remember

    def purge_context_for(recording)
      parent = recording.parent_recording
      return skip_purge(recording, "parent recording is missing") if parent.nil?

      public_path = EdgeCachePaths.public_path_for(parent)
      return skip_purge(recording, "public path is missing") if public_path.blank?

      purge_context(parent, public_path)
    end
    private_class_method :purge_context_for

    def current_recording(recording)
      recording.class.find(recording.id)
    end
    private_class_method :current_recording

    def current_publishable(recording)
      publishable = recording.recordable
      return publishable if publishable.present?

      skip_purge(recording, "publishable #{recording.recordable_id.inspect} is missing")
    end
    private_class_method :current_publishable

    def skip_purge(recording, reason)
      Rails.logger.warn(
        "publishable edge purge skipped for recording #{recording.id.inspect}: #{reason}"
      )
      nil
    end
    private_class_method :skip_purge

    def purge_context(parent, public_path)
      {
        recording: parent,
        recording_id: parent.id,
        root_id: parent.root_recording_id,
        public_path: public_path
      }
    end
    private_class_method :purge_context

    def dispatch_purge(remembered)
      EdgeCache.purge(
        recording: remembered[:recording],
        recording_id: remembered[:recording_id],
        root_id: remembered[:root_id],
        public_path: remembered[:public_path],
        reason: "destroy",
        event: "destroyed"
      )
    end
    private_class_method :dispatch_purge

    def publishable_recording?(recording)
      recording.respond_to?(:recordable_type) &&
        recording.recordable_type.to_s == EdgeCache::PUBLISHABLE_TYPE
    end
  end
end
