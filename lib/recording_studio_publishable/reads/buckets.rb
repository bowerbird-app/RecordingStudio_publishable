# frozen_string_literal: true

module RecordingStudioPublishable
  class Reads
    class << self
      def recordable_ids_for(type_name)
        recordable_set(type_name).dup
      end

      def parent_ids_for
        parent_set.dup
      end

      def parent_loaded?(type_name, recordable_id)
        parent_map.key?(parent_key(type_name, recordable_id))
      end

      def parent_for(type_name, recordable_id)
        parent_map[parent_key(type_name, recordable_id)]
      end

      def store_parent(type_name, recordable_id, recording)
        parent_map[parent_key(type_name, recordable_id)] = recording
      end

      def children_loaded?(parent_id)
        child_map.key?(parent_id.to_s)
      end

      def children_for(parent_id)
        child_map[parent_id.to_s]
      end

      def store_children(parent_id, rows)
        child_map[parent_id.to_s] = rows
      end

      def remembered_recording(id)
        remembered_map[id.to_s]
      end

      def published_checked?(type_name, recordable_id, second)
        published_bucket(type_name, second)[:checked].include?(recordable_id.to_s)
      end

      def published_include?(type_name, recordable_id, second)
        published_bucket(type_name, second)[:ids].include?(recordable_id.to_s)
      end

      def store_published(type_name, second, checked_ids, published_ids)
        bucket = published_bucket(type_name, second)
        checked_ids.each { |id| bucket[:checked].add(id.to_s) }
        published_ids.each { |id| bucket[:ids].add(id.to_s) }
      end

      private

      def forget_recordable_key(type_name, recordable_id)
        return if type_name.blank? || recordable_id.blank?

        parent_map.delete(parent_key(type_name, recordable_id))
        membership = published_membership
        return if membership.nil?

        bucket = membership[type_name]
        return if bucket.nil?

        bucket[:checked].delete(recordable_id.to_s)
        bucket[:ids].delete(recordable_id.to_s)
      end

      def recordable_set(type_name)
        sets = (self.noted_recordable_ids ||= {})
        sets[type_name] ||= Set.new
      end

      def parent_set
        self.noted_parent_ids ||= Set.new
      end

      def parent_map
        self.loaded_parents ||= {}
      end

      def child_map
        self.loaded_children ||= {}
      end

      def remembered_map
        self.remembered_recordings ||= {}
      end

      def parent_key(type_name, recordable_id)
        [type_name, recordable_id.to_s]
      end

      def published_bucket(type_name, second)
        membership = (self.published_membership ||= {})
        current = membership[type_name]
        return current if current && current[:second] == second

        membership[type_name] = { second: second, checked: Set.new, ids: Set.new }
      end
    end
  end
end
