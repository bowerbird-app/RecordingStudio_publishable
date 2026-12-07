# frozen_string_literal: true

module RecordingStudioPublishable
  class Reads
    module PublishedSet
      class << self
        def include?(recordable)
          return false if recordable.nil? || recordable.id.blank?

          type_name = recordable.class.name
          ids = ids_for(recordable, type_name)
          return exists_for?(recordable) if ids.size <= 1

          second = Time.current.to_i
          fill(recordable.class, type_name, ids, second)
          Reads.published_include?(type_name, recordable.id, second)
        end

        private

        def ids_for(recordable, type_name)
          ids = Reads.recordable_ids_for(type_name)
          ids.add(recordable.id.to_s)
          ids
        end

        def fill(klass, type_name, ids, second)
          missing = ids.reject { |id| Reads.published_checked?(type_name, id, second) }
          return if missing.empty?

          found = klass.published.where(id: missing.to_a).ids
          Reads.store_published(type_name, second, missing, found)
        end

        def exists_for?(recordable)
          recordable.class.published.where(id: recordable.id).exists?
        end
      end
    end
  end
end
