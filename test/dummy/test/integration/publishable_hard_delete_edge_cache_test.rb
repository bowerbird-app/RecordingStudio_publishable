# frozen_string_literal: true

require "test_helper"
require "securerandom"
require_relative "../../../support/trashable_flow"

class PublishableHardDeleteEdgeCacheDummyTest < ActiveSupport::TestCase
  # Cache-gem adapter dispatch waits for commit. This class stays off the test
  # transaction so the hard-delete purge assertion can read the adapter payload.
  self.use_transactional_tests = false

  setup do
    RecordingStudioCache.reset_configuration!
    TrashableFlow.snapshot_committed_data!
  end

  teardown do
    RecordingStudioCache.reset_configuration!
    TrashableFlow.clear_committed_data_since_snapshot!
  end

  test "hard delete of a published recording purges the public path after commit" do
    slug = "dummy-hard-delete-#{SecureRandom.hex(4)}"
    article = publish_article("Dummy hard delete", slug: slug)
    purge_payloads = []
    RecordingStudioCache.configure do |config|
      config.edge_cache.enabled = true
      config.edge_cache.purge_adapter = ->(batch) { purge_payloads << batch }
    end
    child = article.fetch(:publishable)
    parent = article.fetch(:parent)
    live_path = RecordingStudioPublishable::Routing.path_for(
      publishable_recording: child,
      publishable: child.recordable,
      parent_recordable_type: "Article"
    )

    child.destroy!
    parent.destroy!

    matching = purge_payloads.flat_map { |batch| batch.fetch(:purges) }.select { |purge| purge[:public_path] == live_path }
    assert_equal 1, matching.size
    batch = purge_payloads.find { |entry| entry.fetch(:purges).any? { |purge| purge[:public_path] == live_path } }
    assert_equal "destroy", matching.first[:reason]
    assert_equal "destroyed", matching.first[:event]
    assert_equal parent.id.to_s, matching.first[:recording_id]
    assert_includes batch.fetch(:tags), "rsc:rec:#{parent.id}"
    refute_includes batch.fetch(:tags), "rsc:root:#{article.fetch(:root).id}"
  end

  def publish_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Dummy hard delete #{slug}"))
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
end
