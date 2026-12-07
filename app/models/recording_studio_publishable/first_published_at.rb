# frozen_string_literal: true

module RecordingStudioPublishable
  module FirstPublishedAt
    extend ActiveSupport::Concern

    included do
      before_save :stamp_first_published_at
      after_save { Reads.clear! }
      after_destroy { Reads.clear! }
    end

    class_methods do
      def remember_first_published_at!(recording)
        publishable = recording&.current_publishable
        return if publishable.blank?

        publishable.stamp_first_published_at
        return unless publishable.will_save_change_to_first_published_at?

        unscoped.where(id: publishable.id).update_all(first_published_at: publishable.first_published_at)
      end
    end

    def stamp_first_published_at
      return if first_published_at.present?
      return unless currently_published?

      now = Time.current
      self.first_published_at = publish_at.present? && publish_at <= now ? publish_at : now
    end
  end
end
