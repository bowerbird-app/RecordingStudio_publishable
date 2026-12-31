# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../test_helper"
require_relative "../dummy/config/environment"
require "devise/test/integration_helpers"
require "rails/test_help"
require "securerandom"
require "active_job/test_helper"
require "active_support/testing/time_helpers"

module SavedHtmlArticleShowProbe
  def show
    Thread.current[:publishable_saved_html_shows] = Thread.current[:publishable_saved_html_shows].to_i + 1
    super
  end
end

ArticlesController.prepend(SavedHtmlArticleShowProbe)

class PublishedSavedHtmlTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers

  TEST_PASSWORD = "PublishableSavedHtmlPassword!2026"

  setup do
    ActiveJob::Base.queue_adapter = :test
    @previous_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache.lookup_store(:memory_store)
    Thread.current[:publishable_saved_html_shows] = 0
  end

  teardown do
    Rails.cache = @previous_cache
    Thread.current[:publishable_saved_html_shows] = nil
    Current.actor = nil if defined?(Current)
  end

  test "a page that did not opt in still renders on every visit" do
    page = publish_page("Unsaved page", slug: "unsaved-page")
    path = "/published/#{page.fetch(:publishable).id}/unsaved-page"

    get path
    assert_response :success
    first_body = response.body

    get path
    assert_response :success
    assert_equal first_body, response.body
    assert_includes cache_control, "private"
  end

  test "an opted-in anonymous html visit stores the page and the next visit skips the inner show" do
    article = publish_article("Saved article", slug: "saved-article")
    path = article_path(article)

    get path
    assert_response :success
    first_body = response.body
    assert_includes first_body, "Saved article"
    assert_equal 1, Thread.current[:publishable_saved_html_shows]
    refute_includes first_body, "csrf-token"

    get path
    assert_response :success
    assert_equal first_body, response.body
    assert_equal 1, Thread.current[:publishable_saved_html_shows]
    assert_includes cache_control, "public"
  end

  test "a signed-in visitor still gets a freshly rendered page" do
    article = publish_article("Member article", slug: "member-article")
    path = article_path(article)

    get path
    assert_response :success
    anonymous_body = response.body
    refute_includes anonymous_body, "Publish now"

    sign_in_editor
    get path
    assert_response :success
    refute_equal anonymous_body, response.body
    assert_includes response.body, "Member article"
    assert_operator Thread.current[:publishable_saved_html_shows], :>=, 2
  end

  test "preview is not served from the saved copy" do
    article = publish_article("Preview saved", slug: "preview-saved")
    path = article_path(article)

    get path
    saved_body = response.body
    shows_after_public = Thread.current[:publishable_saved_html_shows]

    editor = sign_in_editor
    access = RecordingStudioAccessible.bootstrap_owner_access!(
      recording: article.fetch(:root),
      actor: editor
    )
    access.value! if access.respond_to?(:value!)

    get recording_studio_publishable.preview_recording_publishable_path(recording_id: article.fetch(:parent).id)

    assert_response :success
    assert_includes response.body, "Preview saved"
    assert_includes cache_control, "private"
    refute_equal saved_body, response.body
    assert_operator Thread.current[:publishable_saved_html_shows], :>, shows_after_public
  end

  test "an unpublished page is not served from the saved copy" do
    article = publish_article("Soon hidden", slug: "soon-hidden")
    path = article_path(article)

    get path
    assert_response :success
    assert_includes response.body, "Soon hidden"

    RecordingStudioPublishable::Services::Publishables::Transition.call(
      parent_recording: article.fetch(:parent),
      transition: "unpublish"
    ).value!

    get path
    assert_response :not_found
    refute_includes response.body.to_s, "Soon hidden"
  end

  test "json turbo stream xml and text requests do not receive saved html" do
    article = publish_article("Format article", slug: "format-article")
    path = article_path(article)

    get path
    assert_response :success
    saved_body = response.body

    [
      "application/json",
      "text/vnd.turbo-stream.html",
      "application/xml",
      "text/plain"
    ].each do |accept|
      get path, headers: { "Accept" => accept }
      assert_response :not_acceptable
      refute_equal saved_body, response.body.to_s
    end
  end

  test "expires_in drops the saved copy after that time" do
    article = publish_article("Short lived", slug: "short-lived")
    path = article_path(article)

    with_article_saved_html(RecordingStudioPublishable::SavedHtmlPolicy.new(expires_in: 1.minute)) do
      get path
      assert_equal 1, Thread.current[:publishable_saved_html_shows]

      get path
      assert_equal 1, Thread.current[:publishable_saved_html_shows]

      travel 2.minutes
      get path
      assert_response :success
      assert_equal 2, Thread.current[:publishable_saved_html_shows]
    end
  end

  test "nil expires_in keeps the saved copy until a rebuild" do
    article = publish_article("Lasting article", slug: "lasting-article")
    path = article_path(article)

    get path
    assert_equal 1, Thread.current[:publishable_saved_html_shows]

    travel 2.days
    get path
    assert_response :success
    assert_equal 1, Thread.current[:publishable_saved_html_shows]
  end

  test "a saved copy keyed without the default locale is missed and stored again" do
    article = publish_article("Legacy saved locale", slug: "legacy-saved-locale")
    path = article_path(article)
    parent = article.fetch(:parent).reload
    old_html = %(<html lang="fr"><body>Partager legacy</body></html>)
    old_vary = RecordingStudioPublishable::SavedHtml.vary_without_locale(parent)

    RecordingStudioCache.write(
      parent,
      RecordingStudioPublishable::SavedHtml::ENTRY,
      old_html,
      vary: old_vary
    )

    get path
    assert_response :success
    refute_includes response.body, "Partager legacy"
    assert_includes response.body, "Legacy saved locale"
    assert_equal 1, Thread.current[:publishable_saved_html_shows]

    get path
    assert_response :success
    assert_equal 1, Thread.current[:publishable_saved_html_shows]
    leftover = RecordingStudioCache.read(
      parent,
      RecordingStudioPublishable::SavedHtml::ENTRY,
      vary: old_vary
    )
    assert_equal old_html, leftover
  end

  test "delete_for removes the current saved copy and a pre-locale leftover" do
    article = publish_article("Cleanup saved locale", slug: "cleanup-saved-locale")
    path = article_path(article)
    parent = article.fetch(:parent).reload
    old_vary = RecordingStudioPublishable::SavedHtml.vary_without_locale(parent)

    get path
    assert_equal 1, Thread.current[:publishable_saved_html_shows]
    RecordingStudioCache.write(
      parent,
      RecordingStudioPublishable::SavedHtml::ENTRY,
      "<html>legacy leftover</html>",
      vary: old_vary
    )

    RecordingStudioPublishable::SavedHtml.delete_for(parent)

    assert_nil RecordingStudioCache.read(
      parent,
      RecordingStudioPublishable::SavedHtml::ENTRY,
      vary: RecordingStudioPublishable::SavedHtml.vary_for(parent)
    )
    assert_nil RecordingStudioCache.read(
      parent,
      RecordingStudioPublishable::SavedHtml::ENTRY,
      vary: old_vary
    )

    get path
    assert_equal 2, Thread.current[:publishable_saved_html_shows]
  end

  test "the rebuild trigger stores a new copy before the next visit" do
    article = publish_article("Original title", slug: "rebuild-article")
    path = article_path(article)

    get path
    assert_includes response.body, "Original title"
    assert_equal 1, Thread.current[:publishable_saved_html_shows]

    parent = article.fetch(:parent)
    article.fetch(:root).revise(parent) { |recordable| recordable.title = "Rebuilt title" }
    parent.reload
    RecordingStudioPublishable.rebuild_saved_html!(article.fetch(:parent))
    perform_enqueued_jobs only: RecordingStudioPublishable::SavedHtmlRebuildJob

    shows_before_visit = Thread.current[:publishable_saved_html_shows]
    get path
    assert_response :success
    assert_includes response.body, "Rebuilt title"
    refute_includes response.body, "Original title"
    assert_equal shows_before_visit, Thread.current[:publishable_saved_html_shows]
  end

  test "publish and a scheduled go-live enqueue a rebuild" do
    article = draft_article("Scheduled saved", slug: "scheduled-saved")

    assert_enqueued_with(job: RecordingStudioPublishable::SavedHtmlRebuildJob) do
      RecordingStudioPublishable::Services::Publishables::Transition.call(
        parent_recording: article.fetch(:parent),
        transition: "publish"
      ).value!
    end

    RecordingStudioPublishable::Services::Publishables::Transition.call(
      parent_recording: article.fetch(:parent),
      transition: "unpublish"
    ).value!

    freeze_time do
      publish_at = 2.days.from_now
      RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: article.fetch(:parent),
        attributes: {
          slug: "scheduled-saved",
          status: "published",
          publish_at: publish_at,
          time_zone: "UTC"
        }
      ).value!

      travel publish_at - Time.current
      assert_enqueued_with(job: RecordingStudioPublishable::SavedHtmlRebuildJob) do
        RecordingStudioPublishable::WindowTransitionJob.perform_now(
          article.fetch(:parent).id, "publish", publish_at.iso8601
        )
      end
    end
  end

  test "recording helpers expose the public url and the rebuild trigger" do
    article = publish_article("Helper article", slug: "helper-article")
    parent = article.fetch(:parent).reload

    assert_equal parent.recordable.published_url, parent.publishable_public_path
    assert_equal parent.publishable_public_path, parent.publishable_public_url
    assert_equal "https://press.example#{parent.publishable_public_path}",
                 parent.publishable_public_url(host: "press.example")

    assert_enqueued_with(job: RecordingStudioPublishable::SavedHtmlRebuildJob) do
      parent.rebuild_publishable_saved_html!
    end
  end

  test "saved html stays off when the recordable did not opt in" do
    article = publish_article("Cache only", slug: "cache-only")
    path = article_path(article)

    with_article_saved_html(nil) do
      get path
      get path
      assert_equal 2, Thread.current[:publishable_saved_html_shows]
    end
  end

  private

  def publish_page(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Saved workspace #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: title),
      parent_recording: root
    )
    publishable = publish(parent, slug: slug)
    { root: root, parent: parent, publishable: publishable }
  end

  def publish_article(title, slug:)
    article = draft_article(title, slug: slug)
    publish(article.fetch(:parent), slug: slug)
    article.merge(publishable: article.fetch(:parent).reload.publishable_child_recording)
  end

  def draft_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Saved workspace #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Article.create!(title: title),
      parent_recording: root
    )
    { root: root, parent: parent, publishable: parent.publishable_child_recording }
  end

  def publish(parent, slug:)
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent,
      attributes: { slug: slug, status: "published" }
    ).value!
  end

  def article_path(article)
    publishable = article.fetch(:parent).reload.publishable_child_recording
    "/blogs/#{publishable.id}/#{publishable.recordable.slug}"
  end

  def with_article_saved_html(policy)
    Article.class_eval do
      alias_method :publishable_saved_html_original, :publishable_saved_html
      define_method(:publishable_saved_html) { policy }
    end
    yield
  ensure
    Article.class_eval do
      alias_method :publishable_saved_html, :publishable_saved_html_original
      remove_method :publishable_saved_html_original
    end
  end

  def cache_control
    response.headers["Cache-Control"].to_s
  end

  def sign_in_editor
    email = "publishable-saved-#{SecureRandom.hex(4)}@example.com"
    user = User.create!(
      email: email,
      password: TEST_PASSWORD,
      password_confirmation: TEST_PASSWORD
    )
    sign_in user
    user
  end
end
