# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "test_helper"
require_relative "dummy/config/environment"
require "rails/test_help"

module RecordingStudioPublishable
  class EdgeCachePathsTest < ActiveSupport::TestCase
    test "a trashed parent prefers the publishable child trashed with it" do
      article = publish_article("Older live child", slug: "older-live-child")
      parent = article.fetch(:parent)
      older_child = article.fetch(:publishable)
      newer_child = record_extra_publishable_child(parent, slug: "newer-trashed-child")

      previously_trashed_at = 2.days.ago.change(usec: 0)
      parent_trashed_at = 1.hour.ago.change(usec: 0)
      RecordingStudio::Recording.where(id: newer_child.id).update_all(trashed_at: previously_trashed_at)
      RecordingStudio::Recording.where(id: [parent.id, older_child.id]).update_all(trashed_at: parent_trashed_at)
      parent.reload

      path = EdgeCachePaths.public_path_for(parent)

      assert_equal "/blogs/#{older_child.id}/older-live-child", path
      refute_equal "/blogs/#{newer_child.id}/newer-trashed-child", path
    end

    test "a trashed parent falls back to the most recently trashed publishable child" do
      article = publish_article("Fallback child", slug: "fallback-older-child")
      parent = article.fetch(:parent)
      older_child = article.fetch(:publishable)
      newer_child = record_extra_publishable_child(parent, slug: "fallback-newer-child")

      older_trashed_at = 2.days.ago.change(usec: 0)
      newer_trashed_at = 1.hour.ago.change(usec: 0)
      parent_trashed_at = 30.minutes.ago.change(usec: 0)
      RecordingStudio::Recording.where(id: older_child.id).update_all(trashed_at: older_trashed_at)
      RecordingStudio::Recording.where(id: newer_child.id).update_all(trashed_at: newer_trashed_at)
      RecordingStudio::Recording.where(id: parent.id).update_all(trashed_at: parent_trashed_at)
      parent.reload

      path = EdgeCachePaths.public_path_for(parent)

      assert_equal "/blogs/#{newer_child.id}/fallback-newer-child", path
    end

    private

    def publish_article(title, slug:)
      root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Path workspace #{slug}"))
      parent = RecordingStudio::Recording.create!(
        recordable: Article.create!(title: title),
        parent_recording: root
      )
      publishable = RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: parent,
        attributes: { slug: slug, status: "published" }
      ).value!
      { root: root, parent: parent, publishable: publishable }
    end

    def record_extra_publishable_child(parent, slug:)
      drop_single_child_index!
      RecordingStudio::Recording.create!(
        recordable: Publishable.create!(slug: slug, status: "published"),
        parent_recording: parent,
        root_recording_id: parent.root_recording_id
      )
    end

    def drop_single_child_index!
      connection = ActiveRecord::Base.connection
      return unless connection.index_exists?(:recording_studio_recordings,
                                             name: "index_recording_studio_recordings_on_single_child")

      connection.remove_index :recording_studio_recordings,
                              name: "index_recording_studio_recordings_on_single_child"
    end
  end
end
