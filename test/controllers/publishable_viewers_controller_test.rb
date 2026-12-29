# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../test_helper"
require_relative "../dummy/config/environment"
require "devise/test/integration_helpers"
require "rails/test_help"
require "securerandom"

class PublishableViewersControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  TEST_PASSWORD = "PublishableViewerPassword!2026"

  setup do
    RecordingStudioPublishable.configuration.viewer_fragment_providers.clear
    RecordingStudioPublishable.configuration.viewer_reload_origin_checks.clear
  end

  teardown do
    RecordingStudioPublishable.configuration.viewer_fragment_providers.clear
    RecordingStudioPublishable.configuration.viewer_reload_origin_checks.clear
  end

  test "viewer path stays outside published" do
    article = publish_article("Viewer path", slug: "viewer-path")
    path = "/publishable_viewer/#{article.fetch(:publishable).id}"

    refute path.start_with?("/published/")
    get path

    assert_response :success
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_equal "Cookie", response.headers["Vary"]
  end

  test "signed out viewer json is empty" do
    article = publish_article("Viewer signed out", slug: "viewer-signed-out")

    get "/publishable_viewer/#{article.fetch(:publishable).id}",
        headers: { "Accept" => "application/json" }

    assert_response :success
    body = JSON.parse(response.body)
    assert_equal false, body["signed_in"]
    assert_nil body["csrf_token"]
    assert_equal false, body["reload_origin"]
    assert_equal({}, body["fragments"])
    assert_equal "private, no-store", response.headers["Cache-Control"]
  end

  test "signed in viewer json includes csrf fragments and reload origin" do
    article = publish_article("Viewer signed in", slug: "viewer-signed-in")
    RecordingStudioPublishable.register_viewer_fragment("account_nav") do |**|
      "<nav>Account</nav>"
    end
    RecordingStudioPublishable.register_viewer_reload_origin { true }
    sign_in_editor

    with_forgery_protection do
      get "/publishable_viewer/#{article.fetch(:publishable).id}",
          headers: { "Accept" => "application/json" }
    end

    assert_response :success
    body = JSON.parse(response.body)
    assert_equal true, body["signed_in"]
    assert body["csrf_token"].present?, "expected csrf_token, got #{body.inspect}"
    assert_equal true, body["reload_origin"]
    assert_equal "<nav>Account</nav>", body.dig("fragments", "account_nav")
    assert_equal "private, no-store", response.headers["Cache-Control"]
    refute_includes response.headers["Cache-Control"].to_s, "public"
    refute_includes response.headers["Cache-Control"].to_s, "s-maxage"
  end

  test "unknown uuid is a private not found" do
    get "/publishable_viewer/#{SecureRandom.uuid}"

    assert_response :not_found
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_equal "Cookie", response.headers["Vary"]
  end

  test "unpublished uuid is a private not found" do
    article = draft_article("Viewer draft", slug: "viewer-draft")

    get "/publishable_viewer/#{article.fetch(:publishable).id}"

    assert_response :not_found
    assert_equal "private, no-store", response.headers["Cache-Control"]
  end

  private

  def publish_article(title, slug:)
    article = draft_article(title, slug: slug)
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: article.fetch(:parent),
      attributes: { slug: slug, status: "published" }
    ).value!
    article
  end

  def draft_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Viewer workspace #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Article.create!(title: title),
      parent_recording: root
    )
    publishable = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent,
      attributes: { slug: slug, status: "draft" }
    ).value!
    { root: root, parent: parent, publishable: publishable }
  end

  def with_forgery_protection
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  def sign_in_editor
    email = "publishable-viewer-#{SecureRandom.hex(4)}@example.com"
    user = User.create!(
      email: email,
      password: TEST_PASSWORD,
      password_confirmation: TEST_PASSWORD
    )
    sign_in user
    user
  end
end
