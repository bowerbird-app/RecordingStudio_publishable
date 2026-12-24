# frozen_string_literal: true

module RecordingStudioPublishable
  module EdgeCachePaths
    SlugOnly = Data.define(:slug)

    module_function

    def public_path_for(parent, slug: nil)
      child = publishable_child_for_purge(parent)
      return unless child

      publishable = slug.present? ? SlugOnly.new(slug) : child.recordable
      return if publishable.blank?

      Routing.path_for(
        publishable_recording: child,
        publishable: publishable,
        parent_recordable_type: parent.recordable_type
      )
    end

    def purge_paths(resolved, previous_public_path, previous_slug)
      current_path = resolved[:public_path]
      previous_path = previous_public_path.presence || previous_path_for(resolved[:recording], previous_slug)
      paths = [previous_path, current_path].compact.uniq
      paths.empty? ? [current_path] : paths
    end

    def previous_path_for(parent, previous_slug)
      return if previous_slug.blank?

      public_path_for(parent, slug: previous_slug)
    end

    def publishable_child_for_purge(parent)
      return if parent.nil?

      kept = parent.publishable_child_recording if parent.respond_to?(:publishable_child_recording)
      return kept if kept
      return unless defined?(RecordingStudio::Recording)

      RecordingStudio::Recording.where(parent_recording_id: parent.id)
                                .of_type(RecordingStudioPublishable::Publishable)
                                .includes(:recordable)
                                .order(created_at: :desc)
                                .first
    end
  end
end
