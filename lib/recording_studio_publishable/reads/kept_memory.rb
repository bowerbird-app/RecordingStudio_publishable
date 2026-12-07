# frozen_string_literal: true

module RecordingStudioPublishable
  class Reads
    # :kept, :dropped, or :unknown when a recording filter cannot be answered in memory.
    module KeptMemory
      class << self
        def decision(recording)
          return :dropped if recording.nil? || recording.id.blank?

          answers = filters.map { |filter| filter_answer(filter, recording) }
          return :unknown if answers.include?(:unknown)

          answers.all?(:kept) ? :kept : :dropped
        end

        private

        def filters
          RecordingStudio::RecordingFilters.send(:snapshot)
        end

        def filter_answer(filter, recording)
          return predicate_answer(filter, recording) if filter.predicate

          sql_answer(filter, recording)
        end

        def predicate_answer(filter, recording)
          result = filter.predicate.call(recording)
          return :kept if result == true
          return :dropped if result == false

          :unknown
        end

        def sql_answer(filter, recording)
          fragment = filter.sql.call(RecordingStudio::Recording.table_name).to_s.squish
          return :kept if fragment == "1=1"
          return trash_answer(recording) if fragment == trash_sql

          :unknown
        end

        def trash_answer(recording)
          recording.trashed_at.blank? ? :kept : :dropped
        end

        def trash_sql
          "#{RecordingStudio::Recording.table_name}.trashed_at IS NULL"
        end
      end
    end
  end
end
