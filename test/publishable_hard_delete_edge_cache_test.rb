# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "test_helper"
require_relative "dummy/config/environment"
require_relative "support/trashable_flow"
require "rails/test_help"
require "securerandom"

class PublishableHardDeleteEdgeCacheTest < ActiveSupport::TestCase
  # Cache-gem adapter dispatch waits for commit. This class stays off the test
  # transaction so hard-delete purge assertions can read the adapter payload.
  self.use_transactional_tests = false

  setup do
    @purge_payloads = []
    RecordingStudioCache.reset_configuration!
    TrashableFlow.snapshot_committed_data!
    TrashableFlow.install!
  end

  teardown do
    RecordingStudioCache.reset_configuration!
    TrashableFlow.restore!
    TrashableFlow.clear_committed_data_since_snapshot!
  end

  test "hard delete of a published publishable purges its path once after commit" do
    article = publish_article("Hard delete purge", slug: "hard-delete-purge-#{SecureRandom.hex(4)}")
    enable_edge_cache!
    public_path = expected_public_path(article)
    parent = article.fetch(:parent)
    child = article.fetch(:publishable)

    child.destroy!
    parent.destroy!

    matching = adapter_purges.select { |purge| purge[:public_path] == public_path }
    assert_equal 1, matching.size
    purge = matching.first
    batch = matching_batch(public_path)
    assert_equal public_path, purge[:public_path]
    assert_equal "destroy", purge[:reason]
    assert_equal "destroyed", purge[:event]
    assert_equal parent.id.to_s, purge[:recording_id]
    assert_includes batch.fetch(:tags), "rsc:rec:#{parent.id}"
    refute_includes batch.fetch(:tags), "rsc:root:#{article.fetch(:root).id}"
    assert_nil RecordingStudio::Recording.find_by(id: child.id)
    assert_nil RecordingStudio::Recording.find_by(id: parent.id)
  end

  test "rolled back hard delete purges nothing" do
    article = publish_article("Hard delete rollback", slug: "hard-delete-rollback-#{SecureRandom.hex(4)}")
    enable_edge_cache!
    child = article.fetch(:publishable)
    parent = article.fetch(:parent)

    ActiveRecord::Base.transaction do
      child.destroy!
      raise ActiveRecord::Rollback
    end

    assert_empty @purge_payloads
    assert RecordingStudio::Recording.exists?(id: child.id)
    assert RecordingStudio::Recording.exists?(id: parent.id)
  end

  test "hard delete of a draft publishable purges nothing" do
    article = draft_article("Hard delete draft", slug: "hard-delete-draft-#{SecureRandom.hex(4)}")
    enable_edge_cache!
    child = article.fetch(:publishable)
    parent = article.fetch(:parent)

    child.destroy!
    parent.destroy!

    assert_empty @purge_payloads
  end

  test "trashable purge of a published parent purges the former public path once" do
    article = publish_article("Trashable purge", slug: "trashable-purge-#{SecureRandom.hex(4)}")
    enable_edge_cache!
    public_path = expected_public_path(article)
    parent = article.fetch(:parent)
    child = article.fetch(:publishable)

    TrashableFlow.trash!(parent)
    parent.reload
    child.reload
    @purge_payloads.clear

    parent.recording_studio_trashable_purge!

    matching = adapter_purges.select { |purge| purge[:public_path] == public_path }
    assert_equal 1, matching.size
    batch = matching_batch(public_path)
    assert_equal public_path, matching.first[:public_path]
    assert_equal "destroy", matching.first[:reason]
    assert_equal "destroyed", matching.first[:event]
    assert_equal parent.id.to_s, matching.first[:recording_id]
    assert_includes batch.fetch(:tags), "rsc:rec:#{parent.id}"
    refute_includes batch.fetch(:tags), "rsc:root:#{article.fetch(:root).id}"
    assert_nil RecordingStudio::Recording.find_by(id: child.id)
    assert_nil RecordingStudio::Recording.find_by(id: parent.id)
  end

  test "hard delete still succeeds when the public path cannot be resolved" do
    article = publish_article("Missing path", slug: "missing-path-#{SecureRandom.hex(4)}")
    enable_edge_cache!
    child = article.fetch(:publishable)
    parent = article.fetch(:parent)
    publishable_id = child.recordable_id

    RecordingStudioPublishable::Publishable.where(id: publishable_id).delete_all

    child.destroy!

    assert child.destroyed?
    assert_nil RecordingStudio::Recording.find_by(id: child.id)
    assert RecordingStudio::Recording.exists?(id: parent.id)
    assert_empty @purge_payloads
  end

  test "hard delete of an unpublished publishable purges nothing" do
    article = publish_article("Hard delete unpublished", slug: "hard-delete-unpublished-#{SecureRandom.hex(4)}")
    enable_edge_cache!
    parent = article.fetch(:parent)
    child = article.fetch(:publishable)

    RecordingStudioPublishable::Services::Publishables::Transition.call(
      parent_recording: parent,
      transition: "unpublish"
    ).value!
    @purge_payloads.clear

    child.reload.destroy!
    parent.destroy!

    assert_empty @purge_payloads
  end

  private

  def enable_edge_cache!
    payloads = @purge_payloads
    RecordingStudioCache.configure do |config|
      config.edge_cache.enabled = true
      config.edge_cache.purge_adapter = ->(batch) { payloads << batch }
    end
  end

  def publish_article(title, slug:)
    draft_article(title, slug: slug, status: "published")
  end

  def draft_article(title, slug:, status: "draft")
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Hard delete #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Article.create!(title: title),
      parent_recording: root
    )
    publishable = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent,
      attributes: { slug: slug, status: status }
    ).value!
    { root: root, parent: parent, publishable: publishable }
  end

  def expected_public_path(article)
    RecordingStudioPublishable::Routing.path_for(
      publishable_recording: article.fetch(:publishable),
      publishable: article.fetch(:publishable).recordable,
      parent_recordable_type: "Article"
    )
  end

  def adapter_purges
    @purge_payloads.flat_map { |batch| batch.fetch(:purges) }
  end

  def matching_batch(public_path)
    @purge_payloads.find { |batch| batch.fetch(:purges).any? { |purge| purge[:public_path] == public_path } }
  end
end
