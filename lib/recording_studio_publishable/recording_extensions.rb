# frozen_string_literal: true

require "active_support/concern"
require "recording_studio_publishable/publish_rules"

module RecordingStudioPublishable
  module RecordingExtensions
    extend ActiveSupport::Concern

    included do
      scope :currently_published, lambda {
        kept.joins(RecordingStudioPublishable::PublishRules.recording_child_join_sql(self))
            .merge(RecordingStudioPublishable::Publishable.currently_published)
            .distinct
      }
      after_find :note_publishable_read
      before_destroy :remember_publishable_edge_cache_hard_delete
      after_destroy :purge_publishable_edge_cache_hard_delete
    end

    def reload(...)
      RecordingStudioPublishable::Reads.forget_recording!(self)
      super
    end

    def publishable_child_recording
      RecordingStudioPublishable::Reads::ChildLoad.first_child(self)
    end

    def current_publishable
      publishable_child_recording&.recordable
    end

    def currently_published?
      RecordingStudioPublishable::Reads::ChildLoad.published?(self) do
        self.class.currently_published.exists?(id: id)
      end
    end

    def note_publishable_read
      RecordingStudioPublishable::Reads.note_recording(self)
    end

    def published?
      currently_published?
    end

    def draft?
      current_publishable&.draft_state? || false
    end

    def scheduled?
      current_publishable&.scheduled_for_future? || false
    end

    def published_state?
      current_publishable&.published_state? || false
    end

    def draft_state?
      current_publishable&.draft_state? || false
    end

    def scheduled_for_future?
      current_publishable&.scheduled_for_future? || false
    end

    def previously_published?
      current_publishable&.previously_published? || false
    end

    def unpublished?
      current_publishable&.unpublished? || false
    end

    def indexable?
      return false unless recordable.respond_to?(:indexable?)

      parent = RecordingStudioPublishable::PublishRules.newest_kept_parent(recordable)
      parent&.id == id && recordable.indexable?
    end

    def social_image_supported?
      current_publishable&.social_image_supported? || false
    end

    def social_image_attached?
      current_publishable&.social_image_attached? || false
    end

    def publishable_public_path
      return unless respond_to?(:recordable) && recordable.respond_to?(:published_url)

      recordable.published_url
    end

    def publishable_public_url(host: nil, protocol: nil)
      path = publishable_public_path
      return if path.blank?

      return path if host.blank?

      effective_protocol = protocol.presence || "https"
      "#{effective_protocol}://#{host}#{path}"
    end

    def publishable_public_read
      RecordingStudioPublishable::PublicRead.for(self)
    end

    def rebuild_publishable_saved_html!
      RecordingStudioPublishable.rebuild_saved_html!(self)
    end

    def purge_publishable_edge_cache!(reason: nil, event: nil, tags: nil, public_path: nil, # rubocop:disable Metrics/ParameterLists
                                      previous_public_path: nil, scope: nil)
      RecordingStudioPublishable.purge_edge_cache!(
        recording: self,
        reason: reason,
        event: event,
        tags: tags,
        public_path: public_path,
        previous_public_path: previous_public_path,
        scope: scope
      )
    end

    def remember_publishable_edge_cache_hard_delete
      RecordingStudioPublishable::EdgeCacheHardDelete.remember_from_recording(self)
    end

    def purge_publishable_edge_cache_hard_delete
      RecordingStudioPublishable::EdgeCacheHardDelete.purge_remembered(self)
    end
  end
end
