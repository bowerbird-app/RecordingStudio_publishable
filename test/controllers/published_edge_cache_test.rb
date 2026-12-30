# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../test_helper"
require_relative "../dummy/config/environment"
require_relative "../support/trashable_flow"
require "devise/test/integration_helpers"
require "rails/test_help"
require "securerandom"

class PublishedEdgeCacheTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveSupport::Testing::TimeHelpers

  TEST_PASSWORD = "PublishableEdgeCachePassword!2026"

  setup do
    @purge_payloads = []
    RecordingStudioCache.reset_configuration!
  end

  teardown do
    RecordingStudioCache.reset_configuration!
    Article.class_eval do
      remove_method :publishable_edge_cache_tags if method_defined?(:publishable_edge_cache_tags)
    end
  end

  test "edge cache stays off and public headers keep the browser policy" do
    article = publish_article("Edge off", slug: "edge-off")

    with_forgery_protection do
      get article_path(article)
    end

    assert_response :success
    assert_includes cache_control, "public"
    assert_includes cache_control, "max-age=300"
    refute_includes cache_control, "s-maxage"
    assert_predicate cache_tag, :blank?
    refute_includes response.body, "csrf-token"
  end

  test "enabled edge cache writes Cache-Control and Cache-Tag on a public page" do
    article = publish_article("Edge on", slug: "edge-on")
    enable_edge_cache!

    with_forgery_protection do
      get article_path(article)
    end

    assert_response :success
    assert_equal expected_edge_cache_control(max_age: 300, s_maxage: 300, stale_while_revalidate: 60),
                 cache_control
    assert_includes cache_tag, "rsc:root:#{article.fetch(:root).id}"
    assert_includes cache_tag, "rsc:rec:#{article.fetch(:parent).id}"
    refute_includes response.body, "csrf-token"
    refute_includes response.body, "csp-nonce"
    assert_equal "Accept-Encoding", response.headers["Vary"]
    assert_match(/\A"[0-9a-f]{64}"\z/, etag_header)
  end

  test "policy s_maxage and cache tags reach the edge headers" do
    article = publish_article("Tagged article", slug: "tagged-article")
    enable_edge_cache!
    policy = RecordingStudioPublishable::HttpCachePolicy.new(
      public: true,
      max_age: 30,
      s_maxage: 90,
      stale_while_revalidate: 15,
      cache_tags: ["presskit"],
      etag: "tagged"
    )

    with_article_http_cache(->(_request) { policy }) do
      get article_path(article)
    end

    assert_response :success
    assert_equal expected_edge_cache_control(max_age: 30, s_maxage: 90, stale_while_revalidate: 15),
                 cache_control
    assert_includes cache_tag, "presskit"
    assert_includes cache_tag, "rsc:rec:#{article.fetch(:parent).id}"
  end

  test "recordable extra tags join the public Cache-Tag" do
    article = publish_article("Recordable tags", slug: "recordable-tags")
    enable_edge_cache!
    Article.class_eval do
      def publishable_edge_cache_tags
        ["press-center"]
      end
    end

    get article_path(article)

    assert_response :success
    assert_includes cache_tag, "press-center"
  end

  test "private signed-in preview and missing pages never get edge headers" do
    page = publish_page("Private edge", slug: "private-edge")
    article = publish_article("Preview edge", slug: "preview-edge")
    enable_edge_cache!
    policy = RecordingStudioPublishable::HttpCachePolicy.new(public: true, max_age: 30, etag: "actor")

    with_forgery_protection do
      get "/published/#{page.fetch(:publishable).id}/private-edge"
      assert_response :success
      assert_no_store
      assert_predicate cache_tag, :blank?
      assert_includes response.body, "csrf-token"

      with_article_http_cache(lambda { |_request|
        Current.actor.present? ? nil : policy
      }) do
        sign_in_editor
        get article_path(article)
        assert_response :success
        assert_no_store
        assert_predicate cache_tag, :blank?
        assert_includes response.body, "csrf-token"
      end

      editor = sign_in_editor
      access = RecordingStudioAccessible.bootstrap_owner_access!(
        recording: article.fetch(:root),
        actor: editor
      )
      access.value! if access.respond_to?(:value!)

      get recording_studio_publishable.preview_recording_publishable_path(recording_id: article.fetch(:parent).id)
      assert_response :success
      assert_no_store
      assert_predicate cache_tag, :blank?
      assert_includes response.body, "csrf-token"
    end

    get "/published/#{SecureRandom.uuid}/missing-edge"
    assert_response :not_found
    assert_no_store
    assert_predicate cache_tag, :blank?
  end

  test "a matching etag still returns edge headers on 304" do
    article = publish_article("Edge 304", slug: "edge-304")
    enable_edge_cache!

    get article_path(article)
    first_etag = etag_header
    first_tag = cache_tag

    get article_path(article), headers: { "If-None-Match" => first_etag }

    assert_response :not_modified
    assert_equal first_tag, cache_tag
    assert_includes cache_control, "s-maxage=300"
  end

  test "purge helper resolves the parent recording public path and extra tags" do
    article = publish_article("Purge helper", slug: "purge-helper")
    enable_edge_cache!
    child = article.fetch(:publishable)
    parent = article.fetch(:parent)

    payload = RecordingStudioPublishable.purge_edge_cache!(
      recording: child,
      tags: ["presskit"],
      reason: "manual",
      event: "revised"
    )

    assert_equal parent.id.to_s, payload[:recording_id]
    assert_equal expected_public_path(article), payload[:public_path]
    assert_includes payload[:tags], "presskit"
    assert_includes payload[:tags], "rsc:rec:#{parent.id}"
    refute_includes payload[:tags], "rsc:root:#{article.fetch(:root).id}"
    assert_equal "manual", payload[:reason]
    assert_equal "revised", payload[:event]
  end

  test "recording helper purges through the same path" do
    article = publish_article("Recording purge", slug: "recording-purge")
    enable_edge_cache!

    payload = article.fetch(:parent).purge_publishable_edge_cache!(reason: "revise", event: "revised")

    assert_equal article.fetch(:parent).id.to_s, payload[:recording_id]
    assert_equal "revise", payload[:reason]
  end

  test "disabled edge cache leaves purge as a no-op" do
    article = publish_article("Purge off", slug: "purge-off")

    result = RecordingStudioPublishable.purge_edge_cache!(recording: article.fetch(:parent), reason: "manual")

    assert_nil result
    assert_empty @purge_payloads
  end

  test "publish asks the purge helper to drop the parent recording" do
    article = draft_article("Publish purge", slug: "publish-purge")
    enable_edge_cache!

    purged = capture_lifecycle_purges do
      RecordingStudioPublishable::Services::Publishables::Transition.call(
        parent_recording: article.fetch(:parent),
        transition: "publish"
      ).value!
    end

    assert_lifecycle_purge(purged, article, reason: "published", event: "published.recording_studio_publishable")
  end

  test "unpublish asks the purge helper to drop the parent recording" do
    article = publish_article("Lifecycle purge", slug: "lifecycle-purge")
    enable_edge_cache!

    purged = capture_lifecycle_purges do
      RecordingStudioPublishable::Services::Publishables::Transition.call(
        parent_recording: article.fetch(:parent),
        transition: "unpublish"
      ).value!
    end

    assert_lifecycle_purge(purged, article, reason: "unpublished", event: "unpublished.recording_studio_publishable")
  end

  test "unpublish purge payload keeps the former public path" do
    article = publish_article("Unpublish path", slug: "unpublish-path")
    enable_edge_cache!
    former_path = expected_public_path(article)

    payloads = capture_cache_purges do
      unpublish_parent(article.fetch(:parent))
    end

    assert_equal 1, payloads.size
    assert_equal former_path, payloads.first[:public_path]
    refute_nil payloads.first[:public_path]
    assert_equal "unpublished", payloads.first[:reason]
    assert_equal "unpublished.recording_studio_publishable", payloads.first[:event]
    assert_equal article.fetch(:parent).id.to_s, payloads.first[:recording_id]
    assert_nil article.fetch(:parent).reload.publishable_public_path
  end

  test "slug change purges the old public path and the new public path" do
    article = publish_article("Slug path", slug: "old-slug-path")
    enable_edge_cache!
    old_path = expected_public_path(article)
    new_path = "/blogs/#{article.fetch(:publishable).id}/new-slug-path"
    payloads = capture_cache_purges do
      RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: article.fetch(:parent),
        attributes: { slug: "new-slug-path", status: "published" }
      ).value!
    end

    assert_equal([old_path, new_path], payloads.map { |payload| payload[:public_path] })
    payloads.each do |payload|
      assert_equal "revised", payload[:reason]
      assert_equal "revised.recording_studio_publishable", payload[:event]
      assert_equal article.fetch(:parent).id.to_s, payload[:recording_id]
      refute payload.key?(:previous_public_path)
      refute payload.key?(:public_paths)
    end
  end

  test "revise asks the purge helper to drop the parent recording" do
    article = publish_article("Revise purge", slug: "revise-purge")
    enable_edge_cache!

    purged = capture_lifecycle_purges do
      RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: article.fetch(:parent),
        attributes: { slug: "revise-purge", status: "published", seo_title: "Revised SEO" }
      ).value!
    end

    assert_lifecycle_purge(purged, article, reason: "revised", event: "revised.recording_studio_publishable")
  end

  test "scheduled publish asks the purge helper to drop the parent recording" do
    article = draft_article("Scheduled publish purge", slug: "scheduled-publish-purge")
    enable_edge_cache!

    freeze_time do
      publish_at = 2.days.from_now
      RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: article.fetch(:parent),
        attributes: {
          slug: "scheduled-publish-purge",
          status: "published",
          publish_at: publish_at,
          time_zone: "UTC"
        }
      ).value!

      travel publish_at - Time.current
      purged = capture_lifecycle_purges do
        RecordingStudioPublishable::WindowTransitionJob.perform_now(
          article.fetch(:parent).id, "publish", publish_at.iso8601
        )
      end

      assert_lifecycle_purge(purged, article, reason: "published", event: "published.recording_studio_publishable")
    end
  end

  test "scheduled unpublish asks the purge helper to drop the parent recording" do
    article = draft_article("Scheduled unpublish purge", slug: "scheduled-unpublish-purge")
    enable_edge_cache!

    freeze_time do
      unpublish_at = 2.days.from_now
      RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: article.fetch(:parent),
        attributes: {
          slug: "scheduled-unpublish-purge",
          status: "published",
          unpublish_at: unpublish_at,
          time_zone: "UTC"
        }
      ).value!

      travel unpublish_at - Time.current
      purged = capture_lifecycle_purges do
        RecordingStudioPublishable::WindowTransitionJob.perform_now(
          article.fetch(:parent).id, "unpublish", unpublish_at.iso8601
        )
      end

      assert_lifecycle_purge(purged, article, reason: "unpublished", event: "unpublished.recording_studio_publishable")
    end
  end

  test "disabled edge cache leaves a private response etag untouched" do
    response = Struct.new(:headers) do
      def set_header(name, value)
        headers[name] = value
      end

      def delete_header(name)
        headers.delete(name)
      end
    end.new({ "ETag" => '"keep-me"', "Cache-Tag" => "rsc:rec:1" })

    RecordingStudioPublishable::HttpCache.private_no_store!(response)

    assert_equal '"keep-me"', response.headers["ETag"]
    assert_nil response.headers["Cache-Tag"]
    assert_equal "private, no-store", response.headers["Cache-Control"]
  end

  test "enabled edge cache strips etag from a private response" do
    enable_edge_cache!
    response = Struct.new(:headers) do
      def set_header(name, value)
        headers[name] = value
      end

      def delete_header(name)
        headers.delete(name)
      end
    end.new({ "ETag" => '"drop-me"' })

    RecordingStudioPublishable::HttpCache.private_no_store!(response)

    assert_nil response.headers["ETag"]
  end

  test "missing recording id raises instead of purging nothing" do
    enable_edge_cache!

    error = assert_raises(ArgumentError) do
      RecordingStudioPublishable.purge_edge_cache!(recording_id: SecureRandom.uuid)
    end
    assert_match(/could not find recording/, error.message)
  end

  private

  def enable_edge_cache!
    payloads = @purge_payloads
    RecordingStudioCache.configure do |config|
      config.edge_cache.enabled = true
      config.edge_cache.purge_adapter = ->(batch) { payloads << batch }
    end
  end

  def expected_edge_cache_control(max_age:, s_maxage:, stale_while_revalidate:)
    RecordingStudioCache::EdgeCache.cache_control(
      max_age: max_age,
      s_maxage: s_maxage,
      stale_while_revalidate: stale_while_revalidate,
      public: true
    )
  end

  def publish_page(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Edge workspace #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: title),
      parent_recording: root
    )
    publishable = publish(parent, slug: slug)
    { root: root, parent: parent, publishable: publishable }
  end

  def publish_article(title, slug:)
    article = draft_article(title, slug: slug)
    publishable = publish(article.fetch(:parent), slug: slug)
    article.merge(publishable: publishable)
  end

  def draft_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Edge workspace #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Article.create!(title: title),
      parent_recording: root
    )
    { root: root, parent: parent }
  end

  def capture_lifecycle_purges(&)
    purged = []
    RecordingStudioPublishable::EdgeCache.stub(:purge, ->(**kwargs) { purged << kwargs }, &)
    purged
  end

  def capture_cache_purges(&)
    payloads = []
    RecordingStudioCache::EdgeCache.stub(:purge, lambda { |**kwargs|
      payloads << kwargs
      kwargs
    }, &)
    payloads
  end

  def assert_lifecycle_purge(purged, article, reason:, event:)
    assert_equal 1, purged.size
    assert_equal article.fetch(:parent).id, purged.first[:recording].id
    assert_equal reason, purged.first[:reason]
    assert_equal event, purged.first[:event]
  end

  def publish(parent, slug:)
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent,
      attributes: { slug: slug, status: "published" }
    ).value!
  end

  def article_path(article)
    expected_public_path(article)
  end

  def expected_public_path(article)
    RecordingStudioPublishable::Routing.path_for(
      publishable_recording: article.fetch(:publishable),
      publishable: article.fetch(:publishable).recordable,
      parent_recordable_type: "Article"
    )
  end

  def unpublish_parent(parent)
    RecordingStudioPublishable::Services::Publishables::Transition.call(
      parent_recording: parent,
      transition: "unpublish"
    ).value!
  end

  def with_article_http_cache(implementation)
    Article.class_eval do
      alias_method :publishable_http_cache_original, :publishable_http_cache
      define_method(:publishable_http_cache, &implementation)
    end
    yield
  ensure
    Article.class_eval do
      alias_method :publishable_http_cache, :publishable_http_cache_original
      remove_method :publishable_http_cache_original
    end
  end

  def cache_control
    response.headers["Cache-Control"].to_s
  end

  def cache_tag
    response.headers["Cache-Tag"].to_s
  end

  def etag_header
    response.headers["ETag"].to_s
  end

  def assert_no_store
    assert_includes cache_control, "private"
    assert_includes cache_control, "no-store"
    refute_includes cache_control, "public"
  end

  def with_forgery_protection
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  def sign_in_editor
    email = "publishable-edge-#{SecureRandom.hex(4)}@example.com"
    user = User.create!(
      email: email,
      password: TEST_PASSWORD,
      password_confirmation: TEST_PASSWORD
    )
    sign_in user
    user
  end
end

class PublishedEdgeCacheRootPurgeTest < ActionDispatch::IntegrationTest
  # Cache-gem adapter dispatch waits for commit. This class stays off the test
  # transaction so the root-wide purge assertion can read the adapter payload.
  self.use_transactional_tests = false

  setup do
    @purge_payloads = []
    RecordingStudioCache.reset_configuration!
    TrashableFlow.snapshot_committed_data!
  end

  teardown do
    RecordingStudioCache.reset_configuration!
    TrashableFlow.clear_committed_data_since_snapshot!
  end

  test "root-wide purge with scope root includes the root tag" do
    article = publish_article("Root purge", slug: "root-purge-#{SecureRandom.hex(4)}")
    payloads = @purge_payloads
    RecordingStudioCache.configure do |config|
      config.edge_cache.enabled = true
      config.edge_cache.purge_adapter = ->(batch) { payloads << batch }
    end
    parent = article.fetch(:parent)
    root_tag = "rsc:root:#{article.fetch(:root).id}"

    payload = parent.purge_publishable_edge_cache!(reason: "workspace", event: "revised", scope: :root)

    assert_equal parent.id.to_s, payload[:recording_id]
    assert_includes payload[:tags], "rsc:rec:#{parent.id}"
    assert_includes payload[:tags], root_tag
    assert_equal "workspace", payload[:reason]
    refute_nil @purge_payloads.last
    assert_includes @purge_payloads.last[:tags], root_tag
  end

  private

  def publish_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Edge workspace #{slug}"))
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

class PublishedEdgeCacheTrashPurgeTest < ActionDispatch::IntegrationTest
  # Cache-gem adapter dispatch waits for commit. This class stays off the test
  # transaction so the trash purge assertion can read the adapter payload.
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

  test "trash purge payload keeps the former public path after the child is trashed" do
    article = publish_article("Trash path", slug: "trash-path-#{SecureRandom.hex(4)}")
    payloads = @purge_payloads
    RecordingStudioCache.configure do |config|
      config.edge_cache.enabled = true
      config.edge_cache.purge_adapter = ->(batch) { payloads << batch }
    end
    former_path = expected_public_path(article)
    parent = article.fetch(:parent)
    child = article.fetch(:publishable)

    TrashableFlow.trash!(parent)
    parent.reload
    child.reload

    assert parent.trashed_at.present?
    assert_equal parent.trashed_at.to_i, child.trashed_at.to_i
    assert_nil parent.publishable_public_path
    assert_nil parent.publishable_child_recording

    parent.purge_publishable_edge_cache!(reason: "trash", event: "trashed")
    batch = @purge_payloads.last

    refute_nil batch
    purge = batch.fetch(:purges).last
    refute_nil purge
    assert_equal former_path, purge[:public_path]
    refute_nil purge[:public_path]
    assert_equal "trash", purge[:reason]
    assert_equal "trashed", purge[:event]
    assert_equal parent.id.to_s, purge[:recording_id]
    assert purge.key?(:tags)
    assert_includes batch.fetch(:tags), "rsc:rec:#{parent.id}"
    refute_includes batch.fetch(:tags), "rsc:root:#{article.fetch(:root).id}"
  end

  private

  def publish_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Edge workspace #{slug}"))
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

  def expected_public_path(article)
    RecordingStudioPublishable::Routing.path_for(
      publishable_recording: article.fetch(:publishable),
      publishable: article.fetch(:publishable).recordable,
      parent_recordable_type: "Article"
    )
  end
end
