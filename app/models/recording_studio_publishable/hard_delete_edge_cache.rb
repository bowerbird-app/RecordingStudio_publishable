# frozen_string_literal: true

module RecordingStudioPublishable
  module HardDeleteEdgeCache
    extend ActiveSupport::Concern

    included do
      before_destroy :remember_edge_cache_hard_delete
      after_destroy :purge_edge_cache_hard_delete
    end

    def remember_edge_cache_hard_delete
      RecordingStudioPublishable::EdgeCacheHardDelete.remember_from_publishable(self)
    end

    def purge_edge_cache_hard_delete
      RecordingStudioPublishable::EdgeCacheHardDelete.purge_remembered(self)
    end
  end
end
