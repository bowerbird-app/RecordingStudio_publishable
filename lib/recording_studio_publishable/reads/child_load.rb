# frozen_string_literal: true

module RecordingStudioPublishable
  class Reads
    module ChildLoad
      class << self
        def first_child(recording)
          return if recording.nil? || recording.id.blank?
          return single_child(recording) if single?(recording)

          fill_children(parent_ids_including(recording))
          visible_child(recording)
        end

        def published?(recording)
          return false if recording.nil? || recording.id.blank?

          answer = published_from_row(recording)
          return answer unless answer.nil?

          yield
        end

        private

        def published_from_row(recording)
          rows = batched_children(recording)
          return nil if rows.nil?

          case Reads::KeptMemory.decision(recording)
          when :unknown then nil
          when :dropped then false
          else window_answer(rows)
          end
        end

        def visible_child(recording)
          choice = nil
          Array(Reads.children_for(recording.id)).each do |row|
            decision = Reads::KeptMemory.decision(row)
            return single_child(recording) if decision == :unknown
            next unless decision == :kept

            choice = row
            break
          end
          choice
        end

        def window_answer(rows)
          kept_rows = kept_rows(rows)
          return nil if kept_rows.nil?

          child = kept_rows.min_by { |row| row.id.to_s }
          return false if child.nil?
          return nil unless loaded_publishable?(child)

          child.recordable.currently_published?
        end

        def kept_rows(rows)
          kept = []
          rows.each do |row|
            decision = Reads::KeptMemory.decision(row)
            return nil if decision == :unknown

            kept << row if decision == :kept
          end
          kept
        end

        def loaded_publishable?(child)
          child.association(:recordable).loaded? &&
            child.recordable.is_a?(RecordingStudioPublishable::Publishable)
        end

        def batched_children(recording)
          return nil if single?(recording)

          ids = parent_ids_including(recording)
          fill_children(ids)
          Reads.children_for(recording.id) || []
        end

        def single?(recording)
          parent_ids_including(recording).size <= 1
        end

        def parent_ids_including(recording)
          ids = Reads.parent_ids_for
          ids.add(recording.id.to_s)
          ids
        end

        def fill_children(ids)
          missing = ids.reject { |id| Reads.children_loaded?(id) }
          return if missing.empty?

          grouped = group_children(missing)
          missing.each { |id| Reads.store_children(id, grouped[id] || []) }
        end

        def group_children(ids)
          grouped = Hash.new { |hash, key| hash[key] = [] }
          child_relation(ids).each do |child|
            grouped[child.parent_recording_id.to_s] << child
          end
          grouped
        end

        def child_relation(ids)
          RecordingStudio::Recording.where(parent_recording_id: ids.to_a)
                                    .kept
                                    .of_type(RecordingStudioPublishable::Publishable)
                                    .includes(:recordable)
        end

        def single_child(recording)
          recording.child_recordings.kept
                   .of_type(RecordingStudioPublishable::Publishable)
                   .includes(:recordable).first
        end
      end
    end
  end
end
