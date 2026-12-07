# frozen_string_literal: true

module RecordingStudioPublishable
  class Reads
    module ParentLoad
      class << self
        def newest(recordable)
          return if recordable.nil? || recordable.id.blank?

          type_name = recordable.class.name
          ids = ids_for(recordable, type_name)
          return one_parent(recordable) if ids.size <= 1

          fill_parents(type_name, ids)
          Reads.parent_for(type_name, recordable.id)
        end

        private

        def ids_for(recordable, type_name)
          ids = Reads.recordable_ids_for(type_name)
          ids.add(recordable.id.to_s)
          ids
        end

        def fill_parents(type_name, ids)
          missing = ids.reject { |id| Reads.parent_loaded?(type_name, id) }
          return if missing.empty?

          found = newest_by_recordable(type_name, missing)
          missing.each { |id| Reads.store_parent(type_name, id, found[id]) }
        end

        def newest_by_recordable(type_name, ids)
          found = {}
          parent_relation(type_name, ids).each do |recording|
            found[recording.recordable_id.to_s] = prefer(recording)
          end
          found
        end

        def prefer(recording)
          Reads.remembered_recording(recording.id) || recording
        end

        def parent_relation(type_name, ids)
          RecordingStudio::Recording.kept.where(
            recordable_type: type_name,
            recordable_id: ids.to_a
          ).order(:created_at, :id)
        end

        def one_parent(recordable)
          RecordingStudio::Recording.kept.where(
            recordable_type: recordable.class.name,
            recordable_id: recordable.id
          ).order(:created_at, :id).last
        end
      end
    end
  end
end
