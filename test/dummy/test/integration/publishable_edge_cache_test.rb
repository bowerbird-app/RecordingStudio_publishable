# frozen_string_literal: true

require "test_helper"
require "securerandom"
require_relative "../../../support/trashable_flow"

class PublishableEdgeCacheDummyTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  TEST_PASSWORD = "DummyEdgeCachePassword!2026"

  setup do
    RecordingStudioCache.reset_configuration!
  end

  teardown do
    RecordingStudioCache.reset_configuration!
  end

  test "public article omits csrf tags and private page keeps them" do
    article = publish_article("Dummy public cache", slug: "dummy-public-cache")
    page = publish_page("Dummy private cache", slug: "dummy-private-cache")

    with_forgery_protection do
      get "/blogs/#{article.fetch(:publishable).id}/dummy-public-cache"
      assert_response :success
      refute_includes response.body, "csrf-token"
      refute_includes response.body, "csrf-param"
      assert_select "html[data-theme=rounded]"
      assert_select "body[data-recording-studio-default-layout='true']"

      get "/published/#{page.fetch(:publishable).id}/dummy-private-cache"
      assert_response :success
      assert_includes response.body, "csrf-token"
      assert_select "body[data-recording-studio-default-layout='true']"
    end
  end

  test "enabled edge cache keeps public html session free and private html tagged" do
    article = publish_article("Dummy edge public", slug: "dummy-edge-public")
    page = publish_page("Dummy edge private", slug: "dummy-edge-private")
    RecordingStudioCache.configure do |config|
      config.edge_cache.enabled = true
    end

    with_forgery_protection do
      get "/blogs/#{article.fetch(:publishable).id}/dummy-edge-public"
      assert_response :success
      refute_includes response.body, "csrf-token"
      assert_includes response.headers["Cache-Control"].to_s, "s-maxage=300"
      assert_includes response.headers["Cache-Tag"].to_s, "rsc:rec:#{article.fetch(:parent).id}"

      get "/published/#{page.fetch(:publishable).id}/dummy-edge-private"
      assert_response :success
      assert_includes response.body, "csrf-token"
      assert_equal "private, no-store", response.headers["Cache-Control"]
      assert_predicate response.headers["Cache-Tag"].to_s, :blank?
    end
  end

  test "unpublish and slug change purge payloads carry public paths" do
    article = publish_article("Dummy purge paths", slug: "dummy-purge-paths")
    RecordingStudioCache.configure do |config|
      config.edge_cache.enabled = true
      config.edge_cache.purge_adapter = ->(_batch) {}
    end
    child = article.fetch(:publishable)
    parent = article.fetch(:parent)
    live_path = RecordingStudioPublishable::Routing.path_for(
      publishable_recording: child,
      publishable: child.recordable,
      parent_recordable_type: "Article"
    )

    unpublished = capture_cache_purges do
      RecordingStudioPublishable::Services::Publishables::Transition.call(
        parent_recording: parent,
        transition: "unpublish"
      ).value!
    end

    assert_equal live_path, unpublished.last[:public_path]
    refute_nil unpublished.last[:public_path]

    RecordingStudioPublishable::Services::Publishables::Transition.call(
      parent_recording: parent,
      transition: "publish"
    ).value!

    renamed = capture_cache_purges do
      RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: parent,
        attributes: { slug: "dummy-purge-renamed", status: "published" }
      ).value!
    end

    renamed_path = "/blogs/#{child.id}/dummy-purge-renamed"
    assert_equal [live_path, renamed_path], renamed.map { |payload| payload[:public_path] }
  end

  test "preview keeps csrf tags even when edge cache is enabled" do
    article = publish_article("Dummy edge preview", slug: "dummy-edge-preview")
    RecordingStudioCache.configure do |config|
      config.edge_cache.enabled = true
    end
    user = User.create!(
      email: "dummy-edge-#{SecureRandom.hex(4)}@example.com",
      password: TEST_PASSWORD,
      password_confirmation: TEST_PASSWORD
    )
    sign_in user
    access = RecordingStudioAccessible.bootstrap_owner_access!(recording: article.fetch(:root), actor: user)
    access.value! if access.respond_to?(:value!)

    with_forgery_protection do
      get recording_studio_publishable.preview_recording_publishable_path(recording_id: article.fetch(:parent).id)

      assert_response :success
      assert_includes response.body, "csrf-token"
      assert_equal "private, no-store", response.headers["Cache-Control"]
      assert_predicate response.headers["Cache-Tag"].to_s, :blank?
    end
  end

  def capture_cache_purges(&)
    payloads = []
    RecordingStudioCache::EdgeCache.stub(:purge, lambda { |**kwargs|
      payloads << kwargs
      kwargs
    }, &)
    payloads
  end

  def with_forgery_protection
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  private

  def publish_page(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Dummy edge #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: title),
      parent_recording: root
    )
    publishable = publish(parent, slug: slug)
    { root: root, parent: parent, publishable: publishable }
  end

  def publish_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Dummy edge #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Article.create!(title: title),
      parent_recording: root
    )
    publishable = publish(parent, slug: slug)
    { root: root, parent: parent, publishable: publishable }
  end

  def publish(parent, slug:)
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent,
      attributes: { slug: slug, status: "published" }
    ).value!
  end
end

class PublishableEdgeCacheDummyTrashTest < ActionDispatch::IntegrationTest
  # Cache-gem adapter dispatch waits for commit. This class stays off the test
  # transaction so the trash purge assertion can read the adapter payload.
  self.use_transactional_tests = false

  setup do
    RecordingStudioCache.reset_configuration!
    TrashableFlow.snapshot_committed_data!
    TrashableFlow.install!
  end

  teardown do
    RecordingStudioCache.reset_configuration!
    TrashableFlow.restore!
    TrashableFlow.clear_committed_data_since_snapshot!
  end

  test "trash purge adapter payload keeps the public path after recording_studio_trashable_trash!" do
    slug = "dummy-trash-path-#{SecureRandom.hex(4)}"
    article = publish_article("Dummy trash path", slug: slug)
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

    TrashableFlow.trash!(parent)
    parent.reload
    child.reload
    assert parent.trashed_at.present?
    assert_equal parent.trashed_at.to_i, child.trashed_at.to_i

    parent.purge_publishable_edge_cache!(reason: "trash", event: "trashed")
    trash_batch = purge_payloads.last

    refute_nil trash_batch
    trash_purge = trash_batch.fetch(:purges).last
    refute_nil trash_purge
    assert_equal live_path, trash_purge[:public_path]
    refute_nil trash_purge[:public_path]
    assert_equal "trash", trash_purge[:reason]
    assert_equal "trashed", trash_purge[:event]
    assert_includes trash_batch.fetch(:tags), "rsc:rec:#{parent.id}"
    refute_includes trash_batch.fetch(:tags), "rsc:root:#{article.fetch(:root).id}"

    purge_payloads.clear
    parent.purge_publishable_edge_cache!(reason: "workspace", event: "revised", scope: :root)
    root_batch = purge_payloads.last

    refute_nil root_batch
    assert_includes root_batch.fetch(:tags), "rsc:root:#{article.fetch(:root).id}"
    assert_includes root_batch.fetch(:purges).last.fetch(:tags), "rsc:root:#{article.fetch(:root).id}"
  end

  def publish_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Dummy edge #{slug}"))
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
