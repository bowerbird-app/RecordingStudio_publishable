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
