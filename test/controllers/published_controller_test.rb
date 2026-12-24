# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../test_helper"
require_relative "../dummy/config/environment"
require "rails/test_help"
require "securerandom"

class PublishedControllerTest < ActionDispatch::IntegrationTest
  test "publishables layout uses configured layout" do
    controller = RecordingStudioPublishable::PublishablesController.new
    config = Struct.new(:layout).new("application")

    RecordingStudioPublishable.stub(:configuration, config) do
      assert_equal "application", controller.send(:recording_studio_resolved_layout)
    end
  end

  test "nil layout falls through to recording studio then the default layout" do
    controller = RecordingStudioPublishable::PublishablesController.new
    original_gem_layout = RecordingStudioPublishable.configuration.layout
    original_core_layout = RecordingStudio.configuration.layout

    RecordingStudioPublishable.configuration.layout = nil
    RecordingStudio.configuration.layout = nil
    assert_equal "recording_studio/default_layout", controller.send(:recording_studio_resolved_layout)

    RecordingStudio.configuration.layout = "host_shell"
    assert_equal "host_shell", controller.send(:recording_studio_resolved_layout)

    RecordingStudioPublishable.configuration.layout = "admin"
    assert_equal "admin", controller.send(:recording_studio_resolved_layout)

    RecordingStudioPublishable.configuration.layout = false
    assert_equal false, controller.send(:recording_studio_resolved_layout)

    RecordingStudioPublishable.configuration.layout = ->(controller:) { "from-#{controller.class.name}" }
    assert_equal "from-RecordingStudioPublishable::PublishablesController",
                 controller.send(:recording_studio_resolved_layout)
  ensure
    RecordingStudioPublishable.configuration.layout = original_gem_layout
    RecordingStudio.configuration.layout = original_core_layout
  end

  test "public layout uses the per-type layout and falls through when that is nil" do
    controller = RecordingStudioPublishable::PublishedController.new
    renderers = RecordingStudioPublishable.configuration.public_renderer_configs
    original_page = renderers["Page"]
    original_gem_layout = RecordingStudioPublishable.configuration.layout
    original_core_layout = RecordingStudio.configuration.layout
    RecordingStudioPublishable.configuration.register_public_renderer("Page", layout: "pages")
    controller.instance_variable_set(:@parent_recording, Struct.new(:recordable_type).new("Page"))

    assert_equal "pages", controller.send(:resolve_public_layout)

    RecordingStudioPublishable.configuration.register_public_renderer("Page", layout: false)
    assert_equal false, controller.send(:resolve_public_layout)

    RecordingStudioPublishable.configuration.register_public_renderer("Page")
    RecordingStudioPublishable.configuration.layout = nil
    RecordingStudio.configuration.layout = nil
    assert_equal "recording_studio/default_layout", controller.send(:resolve_public_layout)
  ensure
    if original_page
      renderers["Page"] = original_page
    else
      renderers.delete("Page")
    end
    RecordingStudioPublishable.configuration.layout = original_gem_layout
    RecordingStudio.configuration.layout = original_core_layout
  end

  test "published routes use the blank engine layout when that layout is configured" do
    original_layout = RecordingStudioPublishable.configuration.layout
    RecordingStudioPublishable.configuration.layout = "recording_studio_publishable/application"
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Page.create!(title: "Public page"),
                                                          parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: {
        slug: "public-page",
        status: "published",
        seo_title: "Public page SEO",
        seo_description: "Search description for the public page"
      }
    ).value

    get "/published/#{publishable_recording.id}/public-page"

    assert_response :success
    assert_includes response.body, "recording_studio-publishable-layout"
    refute_includes response.body, "flat-pack-sidebar-layout"
    assert_select "title", text: "Public page SEO"
  ensure
    RecordingStudioPublishable.configuration.layout = original_layout
  end

  test "published content is reachable without signing in" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Page.create!(title: "Public page"),
                                                          parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: "public-page", status: "published" }
    ).value

    get "/published/#{publishable_recording.id}/public-page"

    assert_response :success
    assert_includes response.body, "Public page"
  end

  test "published page shows parent recordable details" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Page.create!(title: "Public page"),
                                                          parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: "public-page", status: "published" }
    ).value

    get "/published/#{publishable_recording.id}/public-page"

    assert_response :success
    assert_select "title", count: 1
    assert_select "title", text: "Public page"
    assert_select "meta[property='og:title']", count: 1
    assert_select "meta[property='og:site_name']", count: 1
    assert_includes response.body, 'property="og:title" content="Public page"'
    assert_includes response.body, 'property="og:site_name" content="Publishable Demo"'
    assert_includes response.body, 'property="og:image" content="https://example.test/studio-card.png"'
    refute_includes response.body, "og:image:width"
    assert_select "h1", text: "Public page"
    refute_includes response.body, "<title>Public page SEO</title>"
    assert_includes response.body, '<meta name="robots"'
    assert_includes response.body, "Rendered through the parent type&#39;s conventional public template."
    assert_includes response.body, "Page title:"
    assert_includes response.body, "Public page"
    refute_includes response.body, 'name="description"'
    refute_includes response.body, 'property="og:description"'
    refute_includes response.body, 'name="twitter:description"'
  end

  test "published page keeps the seo title in the document title" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Page.create!(title: "Public page"),
                                                          parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: {
        slug: "public-page",
        status: "published",
        seo_title: "Public page SEO"
      }
    ).value

    get "/published/#{publishable_recording.id}/public-page"

    assert_response :success
    assert_select "title", count: 1, text: "Public page SEO"
    assert_select "h1", count: 1, text: "Public page"
    assert_select "meta[property='og:title']", count: 1
    assert_includes response.body, 'property="og:title" content="Public page SEO"'
    assert_includes response.body, 'property="og:site_name" content="Publishable Demo"'
  end

  test "html published page still renders" do
    publishable_recording = publish_public_page(title: "Public page", slug: "public-page")

    get "/published/#{publishable_recording.id}/public-page"

    assert_response :success
    assert_includes response.body, "Public page"
  end

  test "json published page returns not acceptable" do
    assert_published_format_not_acceptable("application/json")
  end

  test "turbo stream published page returns not acceptable" do
    assert_published_format_not_acceptable("text/vnd.turbo-stream.html")
  end

  test "xml published page returns not acceptable" do
    assert_published_format_not_acceptable("application/xml")
  end

  test "plain text published page returns not acceptable" do
    assert_published_format_not_acceptable("text/plain")
  end

  test "published page falls back to the gem template when the conventional template is missing" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Page.create!(title: "Missing template page"),
                                                          parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: "public-page", status: "published" }
    ).value

    controller = RecordingStudioPublishable::PublishedController
    original = controller.instance_method(:public_template)
    controller.define_method(:public_template) { "missing/template" }
    begin
      get "/published/#{publishable_recording.id}/public-page"
    ensure
      controller.define_method(:public_template, original)
    end

    assert_response :success
    assert_includes response.body, "Parent recordable"
    assert_includes response.body, "Page"
  end

  test "missing html fallback still raises" do
    publishable_recording = publish_public_page(title: "Missing fallback page", slug: "public-page")
    controller = RecordingStudioPublishable::PublishedController
    original_template = controller.instance_method(:public_template)
    original_render = controller.instance_method(:render)

    controller.define_method(:public_template) { "missing/template" }
    controller.define_method(:render) do |*args, **kwargs, &block|
      template = kwargs[:template]
      template ||= args.first[:template] if args.first.is_a?(Hash)
      raise ActionView::MissingTemplate.new([], template.to_s, [], false, {}) if template.present?

      original_render.bind_call(self, *args, **kwargs, &block)
    end

    begin
      assert_raises(ActionView::MissingTemplate) do
        get "/published/#{publishable_recording.id}/public-page"
      end
    ensure
      controller.define_method(:public_template, original_template)
      controller.define_method(:render, original_render)
    end
  end

  test "stale slugs redirect to the canonical path" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Page.create!(title: "Public page"),
                                                          parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: "public-page", status: "published" }
    ).value

    get "/published/#{publishable_recording.id}/old-slug"

    assert_response :redirect
    assert_equal "/published/#{publishable_recording.id}/public-page", response.location.sub(%r{^https?://[^/]+}, "")
  end

  test "custom article public path is reachable via configured prefix" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Article.create!(title: "Blog post"),
                                                          parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: "blog-post", status: "published" }
    ).value

    get "/blogs/#{publishable_recording.id}/blog-post"

    assert_response :success
    assert_includes response.body, "Blog post"
    assert_select "title", count: 1
    assert_select "title", text: "Blog post | Notes"
    assert_select "meta[property='og:title']", count: 1
    assert_select "meta[property='og:site_name']", count: 1
    assert_includes response.body, 'property="og:title" content="Blog post | Notes"'
    assert_includes response.body, 'property="og:site_name" content="Publishable Demo"'
    refute_includes response.body, "og:image:width"
    assert_match %r{property="og:image" content="https?://[^"]+/icon\.png"}, response.body
    refute_match "studio-card.png", response.body
    assert_includes response.body, '<meta name="robots" content="index,follow">'
    assert_includes response.body, '<link rel="canonical"'
  end

  test "published noindex page emits robots and is not indexable" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    page = Page.create!(title: "Hidden page")
    parent_recording = RecordingStudio::Recording.create!(recordable: page, parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: "hidden-page", status: "published", meta_robots: "noindex,follow" }
    ).value

    get "/published/#{publishable_recording.id}/hidden-page"

    assert_response :success
    assert_includes response.body, '<meta name="robots" content="noindex,follow">'
    refute page.reload.indexable?
  end

  test "missing html public page renders the flatpack 404 in the public layout" do
    get "/published/#{SecureRandom.uuid}/missing-page"

    assert_public_html_not_found
    assert_select "body[data-recording-studio-default-layout='true']"
    assert_select ".fp-empty-state"
    assert_select "h3", text: "This page isn't here"
    assert_select "p", text: "The link may be old, or the page isn't live."
  end

  test "unpublished html public page renders the flatpack 404 without leaking metadata" do
    secret_title = "zz-unpublished-title-4c1e"
    secret_slug = "zz-unpublished-slug-4c1e"
    secret_seo = "zz-unpublished-seo-4c1e"
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: secret_title),
      parent_recording: root
    )
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: {
        slug: secret_slug,
        status: "draft",
        seo_title: secret_seo,
        seo_description: secret_seo
      }
    ).value

    get "/published/#{publishable_recording.id}/other-slug"

    assert_public_html_not_found
    assert_select "body[data-recording-studio-default-layout='true']"
    assert_select ".fp-empty-state"
    assert_select "h3", text: "This page isn't here"
    refute_includes response.body, secret_title
    refute_includes response.body, secret_slug
    refute_includes response.body, secret_seo
  end

  test "missing json public page stays a bare not found" do
    get "/published/#{SecureRandom.uuid}/missing-page.json"

    assert_response :not_found
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_empty response.body
    refute_includes response.body.to_s, "fp-empty-state"
    refute_includes response.body.to_s, "This page isn't here"
  end

  test "missing turbo stream public page stays a bare not found" do
    get "/published/#{SecureRandom.uuid}/missing-page",
        headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :not_found
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_empty response.body
    refute_includes response.body.to_s, "fp-empty-state"
  end

  test "unpublished json public page stays a bare not found" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: "Hidden json page"),
      parent_recording: root
    )
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: "hidden-json-page", status: "draft" }
    ).value

    get "/published/#{publishable_recording.id}/hidden-json-page.json"

    assert_response :not_found
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_empty response.body
    refute_includes response.body.to_s, "Hidden json page"
  end

  test "html 404 uses the configured public layout" do
    original_layout = RecordingStudioPublishable.configuration.layout
    RecordingStudioPublishable.configuration.layout = "recording_studio_publishable/application"

    get "/published/#{SecureRandom.uuid}/missing-layout-page"

    assert_public_html_not_found
    assert_includes response.body, "recording_studio-publishable-layout"
    assert_select ".fp-empty-state"
  ensure
    RecordingStudioPublishable.configuration.layout = original_layout
  end

  test "draft public pages are not found" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Page.create!(title: "Draft page"),
                                                          parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: "draft-page", status: "draft" }
    ).value

    get "/published/#{publishable_recording.id}/draft-page"

    assert_response :not_found
  end

  test "scheduled public pages are not found" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Page.create!(title: "Scheduled page"),
                                                          parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: {
        slug: "scheduled-page",
        status: "published",
        publish_at: 2.days.from_now,
        time_zone: "UTC"
      }
    ).value

    get "/published/#{publishable_recording.id}/scheduled-page"

    assert_response :not_found
  end

  test "published article uses the excerpt when saved descriptions are blank" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    article = Article.create!(title: "Blog post", excerpt: "<p>Launch notes for the press kit.</p>")
    parent_recording = RecordingStudio::Recording.create!(recordable: article, parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: "blog-post", status: "published" }
    ).value

    get "/blogs/#{publishable_recording.id}/blog-post"

    assert_response :success
    assert_includes response.body, 'name="description" content="Launch notes for the press kit."'
    assert_includes response.body, 'property="og:description" content="Launch notes for the press kit."'
    assert_includes response.body, 'name="twitter:description" content="Launch notes for the press kit."'
    refute_includes response.body, "<p>Launch notes"
  end

  test "published article keeps saved descriptions ahead of the excerpt" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    article = Article.create!(title: "Blog post", excerpt: "Excerpt that should wait")
    parent_recording = RecordingStudio::Recording.create!(recordable: article, parent_recording: root)
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: {
        slug: "blog-post",
        status: "published",
        seo_title: "Saved search title",
        seo_description: "Saved search line",
        social_description: "Saved card line"
      }
    ).value

    get "/blogs/#{publishable_recording.id}/blog-post"

    assert_response :success
    assert_select "title", text: "Saved search title"
    assert_includes response.body, 'name="description" content="Saved search line"'
    assert_includes response.body, 'property="og:description" content="Saved card line"'
    refute_includes response.body, "Excerpt that should wait"
    refute_includes response.body, "Blog post | Notes"
  end

  test "draft scheduled and unpublished articles do not publish the excerpt" do
    secret = "zz-private-excerpt-9f3a"
    pages = [
      { slug: "draft-notes", status: "draft" },
      { slug: "later-notes", status: "published", publish_at: 2.days.from_now, time_zone: "UTC" },
      {
        slug: "expired-notes",
        status: "published",
        publish_at: 2.days.ago,
        unpublish_at: 1.day.ago,
        time_zone: "UTC"
      }
    ]

    pages.each do |attributes|
      root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
      article = Article.create!(title: "Hidden notes", excerpt: secret)
      parent_recording = RecordingStudio::Recording.create!(recordable: article, parent_recording: root)
      publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
        parent_recording: parent_recording,
        attributes: attributes
      ).value

      get "/blogs/#{publishable_recording.id}/#{attributes.fetch(:slug)}"

      assert_response :not_found, attributes.fetch(:slug)
      refute_includes response.body, secret
    end
  end

  private

  def publish_public_page(title:, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Public workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Page.create!(title: title),
                                                          parent_recording: root)
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: slug, status: "published" }
    ).value
  end

  def assert_public_html_not_found
    assert_response :not_found
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_includes response.media_type.to_s, "html"
  end

  def assert_published_format_not_acceptable(accept)
    publishable_recording = publish_public_page(title: "Public page", slug: "public-page")

    get "/published/#{publishable_recording.id}/public-page", headers: { "Accept" => accept }

    assert_response :not_acceptable
  end
end
