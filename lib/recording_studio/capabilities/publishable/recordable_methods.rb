# frozen_string_literal: true

require "active_support/concern"
require "recording_studio_publishable/reads"

module RecordingStudio
  module Capabilities
    module Publishable
      module RecordableMethods
        extend ActiveSupport::Concern

        def self.configure!(base, **options)
          RecordingStudioPublishable::AfterPublish.validate!(options)
          RecordingStudioPublishable::Defaults.validate!(options)
          RecordingStudioPublishable::Reload.validate!(options)
          path = options.fetch(:path, RecordingStudioPublishable::Configuration::DEFAULT_PUBLIC_PATH)
          configured_path = RecordingStudioPublishable.configuration.public_path_for(base.name)
          effective_path = path
          if path == RecordingStudioPublishable::Configuration::DEFAULT_PUBLIC_PATH &&
             configured_path != RecordingStudioPublishable::Configuration::DEFAULT_PUBLIC_PATH
            effective_path = configured_path
          end

          RecordingStudioPublishable.configuration.register_public_renderer(
            base.name,
            controller: options[:public_controller],
            action: options[:public_action],
            layout: options[:public_layout],
            path: effective_path
          )
        end

        included do
          after_find :note_publishable_recordable_read if respond_to?(:after_find)
        end

        def note_publishable_recordable_read
          RecordingStudioPublishable::Reads.note_recordable(self)
        end

        def reload(...)
          RecordingStudioPublishable::Reads.forget_recordable!(self)
          super
        end

        class_methods do
          def published
            joins_publishable_scope.merge(RecordingStudioPublishable::Publishable.currently_published).distinct
          end

          def published_in(range_or_time)
            return none if range_or_time.blank?

            publish_window = range_or_time.is_a?(Range) ? range_or_time : (Time.current..range_or_time)

            published.where(recording_studio_publishable_publishables: { publish_at: publish_window })
          end

          def scheduled
            joins_publishable_scope.merge(RecordingStudioPublishable::Publishable.scheduled).distinct
          end

          def scheduled_in(range_or_time)
            return none if range_or_time.blank?

            publish_window = range_or_time.is_a?(Range) ? range_or_time : (Time.current..range_or_time)

            scheduled.where(recording_studio_publishable_publishables: { publish_at: publish_window })
          end

          def draft
            joins_publishable_scope.merge(RecordingStudioPublishable::Publishable.draft).distinct
          end

          def unpublished
            joins_publishable_scope.merge(RecordingStudioPublishable::Publishable.unpublished).distinct
          end

          def unpublished_in(range_or_time)
            return none if range_or_time.blank?

            unpublish_window = range_or_time.is_a?(Range) ? range_or_time : (Time.current..range_or_time)

            unpublished.where(recording_studio_publishable_publishables: { unpublish_at: unpublish_window })
          end

          def indexable
            indexable_join_scope.merge(indexable_robots_scope).merge(indexable_url_scope)
          end

          def indexable_url?(url)
            return false if url.blank?

            value = url.to_s.strip
            return true if value.start_with?("/")

            uri = URI.parse(value)
            %w[http https].include?(uri.scheme) && uri.host.present?
          rescue URI::InvalidURIError
            false
          end

          private

          def indexable_join_scope
            quoted_recordable_type = connection.quote(name)
            joins(indexable_scope_join_sql(quoted_recordable_type)).distinct
          end

          def indexable_robots_scope
            RecordingStudioPublishable::Publishable.currently_published.where(
              RecordingStudioPublishable::PublishRules.allow_index_sql
            )
          end

          def indexable_url_scope
            RecordingStudioPublishable::Publishable.where(
              RecordingStudioPublishable::PublishRules.allow_canonical_sql
            )
          end

          def indexable_scope_join_sql(quoted_recordable_type)
            publishable_scope_join_sql(quoted_recordable_type)
          end

          def joins_publishable_scope
            joins(publishable_scope_join_sql(connection.quote(name)))
          end

          def publishable_scope_join_sql(quoted_recordable_type)
            RecordingStudioPublishable::PublishRules.recordable_join_sql(self, quoted_type: quoted_recordable_type)
          end
        end

        def published?
          RecordingStudioPublishable::Reads::PublishedSet.include?(self)
        end

        def draft?
          self.class.draft.where(id: id).exists?
        end

        def scheduled?
          self.class.scheduled.where(id: id).exists?
        end

        def unpublished?
          self.class.unpublished.where(id: id).exists?
        end

        def indexable?
          self.class.indexable.where(id: id).exists? && indexable_url.present?
        end

        def indexable_url
          return unless published?

          publishable = current_publishable_for_index
          return if publishable.blank?
          return if RecordingStudioPublishable::PublishRules.hides_from_index?(publishable.meta_robots)

          url = publishable.canonical_url.presence || published_url
          url if self.class.indexable_url?(url)
        end

        def published_url
          parent_recording = RecordingStudioPublishable::PublishRules.newest_kept_parent(self)
          return if parent_recording.blank?

          publishable_recording = if parent_recording.respond_to?(:publishable_child_recording)
                                    parent_recording.publishable_child_recording
                                  end
          publishable = publishable_recording&.recordable
          return if publishable.blank? || !publishable.currently_published?

          RecordingStudioPublishable::Routing.url_for(
            publishable_recording: publishable_recording,
            publishable: publishable,
            parent_recordable_type: self.class.name
          )
        rescue StandardError
          nil
        end

        def current_publishable_for_index
          parent_recording = RecordingStudioPublishable::PublishRules.newest_kept_parent(self)
          return if parent_recording.blank?

          if parent_recording.respond_to?(:current_publishable)
            parent_recording.current_publishable
          else
            parent_recording.publishable_child_recording&.recordable
          end
        rescue StandardError
          nil
        end
      end
    end
  end
end
