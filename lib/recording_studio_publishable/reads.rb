# frozen_string_literal: true

require "active_support/current_attributes"

module RecordingStudioPublishable
  # Notes from the current request. Reset between requests and tests.
  # A publishable save, Update, or reload drops the notes so the next read is fresh.
  class Reads < ActiveSupport::CurrentAttributes
    PUBLISHABLE_TYPE = "RecordingStudioPublishable::Publishable"

    attribute :noted_recordable_ids, :noted_parent_ids, :loaded_parents,
              :loaded_children, :published_membership, :remembered_recordings

    class << self
      def note_recordable(recordable)
        return unless recordable.respond_to?(:id) && recordable.id.present?

        note_recordable_key(recordable.class.name, recordable.id)
      end

      def note_recording(recording)
        return unless noteable_recording?(recording)

        remembered_map[recording.id.to_s] ||= recording
        parent_set.add(recording.id.to_s)
        note_recordable_key(recording.recordable_type, recording.recordable_id)
      end

      def clear!
        reset
      end

      def forget_recording!(recording)
        return if recording.nil? || recording.id.blank?

        id = recording.id.to_s
        remembered_map.delete(id)
        child_map.delete(id)
        forget_recordable_key(recording.recordable_type, recording.recordable_id)
      end

      def forget_recordable!(recordable)
        return unless recordable.respond_to?(:id) && recordable.id.present?

        forget_recordable_key(recordable.class.name, recordable.id)
      end

      private

      def noteable_recording?(recording)
        recording.respond_to?(:id) && recording.id.present? &&
          recording.recordable_type.present? && recording.recordable_type != PUBLISHABLE_TYPE
      end

      def note_recordable_key(type_name, recordable_id)
        return if type_name.blank? || recordable_id.blank? || type_name == PUBLISHABLE_TYPE

        recordable_set(type_name).add(recordable_id.to_s)
      end
    end
  end
end

require "recording_studio_publishable/reads/buckets"
require "recording_studio_publishable/reads/kept_memory"
require "recording_studio_publishable/reads/parent_load"
require "recording_studio_publishable/reads/child_load"
require "recording_studio_publishable/reads/published_set"
