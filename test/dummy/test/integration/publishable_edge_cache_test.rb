# frozen_string_literal: true

require "test_helper"
require "securerandom"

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

  test "unpublish trash and slug change purge payloads carry public paths" do
    article = publish_article("Dummy purge paths", slug: "dummy-purge-paths")
    RecordingStudioCache.configure do |config|
      config.edge_cache.enabled = true
      config.edge_cache.purge_adapter = ->(_payload) {}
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

    RecordingStudio::Recording.where(id: [parent.id, child.id]).update_all(trashed_at: Time.current)
    parent.reload
    trash_payload = parent.purge_publishable_edge_cache!(reason: "trash", event: "trashed")

    assert_equal renamed_path, trash_payload[:public_path]
    refute_nil trash_payload[:public_path]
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
