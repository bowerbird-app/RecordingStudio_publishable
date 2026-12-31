# frozen_string_literal: true

require "test_helper"

# Dummy already loads Internationalization. This host-style around_action
# matches that shape so the published page sees a visitor locale without
# adding a gem.
module DummyHostStyleLocaleAroundAction
  def apply_dummy_host_style_locale(&)
    return yield unless Thread.current[:publishable_dummy_host_style_locale]

    I18n.with_locale(dummy_host_style_locale, &)
  end

  def dummy_host_style_locale
    explicit = recording_studio_explicit_locale if respond_to?(:recording_studio_explicit_locale, true)
    return explicit if explicit.present?

    stored = cookies["recording_studio_locale"]
    return stored if stored.present?

    accept = request.headers["Accept-Language"].to_s
    return "fr" if accept.downcase.include?("fr")

    I18n.default_locale
  end
end

RecordingStudioPublishable::PublishedController.prepend(DummyHostStyleLocaleAroundAction)
RecordingStudioPublishable::PublishedController.around_action :apply_dummy_host_style_locale

class PublishablePublicLocaleDummyTest < ActionDispatch::IntegrationTest
  setup do
    @previous_shell = RecordingStudioPublishable.configuration.edge_cache_signed_in_shell
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = false
    Thread.current[:publishable_dummy_host_style_locale] = true
  end

  teardown do
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = @previous_shell
    Thread.current[:publishable_dummy_host_style_locale] = nil
  end

  test "dummy cacheable page ignores Accept-Language and stays public" do
    article = publish_article("Dummy cacheable locale", slug: "dummy-cacheable-locale")

    get "/blogs/#{article.fetch(:publishable).id}/dummy-cacheable-locale",
        headers: { "Accept-Language" => "fr-FR,fr;q=0.9" }

    assert_response :success
    assert_includes response.headers["Cache-Control"].to_s, "public"
    assert_select "html[lang=en]"
    assert_select "title", text: /Dummy cacheable locale/
    refute_includes response.body, "Partager"
  end

  test "dummy private page keeps the visitor language" do
    page = publish_page("Dummy private locale", slug: "dummy-private-locale")

    get "/published/#{page.fetch(:publishable).id}/dummy-private-locale",
        headers: { "Accept-Language" => "fr-FR,fr;q=0.9" }

    assert_response :success
    assert_includes response.headers["Cache-Control"].to_s, "no-store"
    assert_select "html[lang=fr]"
    assert_includes response.body, "Partager"
  end

  private

  def publish_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Dummy locale #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Article.create!(title: title),
      parent_recording: root
    )
    publishable = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent,
      attributes: { slug: slug, status: "published" }
    ).value!
    { parent: parent, publishable: publishable }
  end

  def publish_page(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Dummy locale #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: title),
      parent_recording: root
    )
    publishable = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent,
      attributes: { slug: slug, status: "published" }
    ).value!
    { parent: parent, publishable: publishable }
  end
end
