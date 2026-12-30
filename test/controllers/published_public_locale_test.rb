# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../test_helper"
require_relative "../dummy/config/environment"
require "devise/test/integration_helpers"
require "rails/test_help"
require "securerandom"
require "active_job/test_helper"

# Host-style locale switch. Dummy already loads Internationalization, which
# uses the same around_action shape. These tests do not add that gem; they
# install this around_action so a cacheable page is exercised the way a host
# sets locale: explicit cookie, then profile, then Accept-Language.
module HostStyleLocaleAroundAction
  def self.profile_locales
    @profile_locales ||= {}
  end

  def apply_host_style_locale(&)
    return yield unless Thread.current[:publishable_host_style_locale]

    I18n.with_locale(host_style_locale, &)
  end

  def host_style_locale
    explicit = recording_studio_explicit_locale if respond_to?(:recording_studio_explicit_locale, true)
    return explicit if usable_host_style_locale?(explicit)

    profile = HostStyleLocaleAroundAction.profile_locales[host_style_user_id]
    return profile if usable_host_style_locale?(profile)

    stored = cookies["recording_studio_locale"]
    return stored if usable_host_style_locale?(stored)

    accept = request.headers["Accept-Language"].to_s
    return "fr" if accept.downcase.include?("fr")

    I18n.default_locale
  end

  def usable_host_style_locale?(locale)
    locale.present? && I18n.available_locales.map(&:to_s).include?(locale.to_s)
  end

  def host_style_user_id
    current_user.id if respond_to?(:current_user) && current_user
  end
end

module PublicLocaleRenderProbe
  def render_public_template(template, layout)
    Thread.current[:publishable_locale_during_render] = I18n.locale
    raise ArgumentError, "publishable locale render boom" if Thread.current[:publishable_locale_raise_on_render]

    super
  end

  def serve_saved_public_html
    served = super
    Thread.current[:publishable_locale_during_saved_html] = I18n.locale if served
    served
  end

  def render_decided_public_publishable_page
    super
  ensure
    Thread.current[:publishable_locale_after_render] = I18n.locale
  end
end

RecordingStudioPublishable::PublishedController.prepend(HostStyleLocaleAroundAction)
RecordingStudioPublishable::PublishedController.around_action :apply_host_style_locale
RecordingStudioPublishable::PublishedController.prepend(PublicLocaleRenderProbe)

class PublishedPublicLocaleTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  TEST_PASSWORD = "PublishableLocalePassword!2026"
  FRENCH = { "Accept-Language" => "fr-FR,fr;q=0.9" }.freeze

  setup do
    @previous_shell = RecordingStudioPublishable.configuration.edge_cache_signed_in_shell
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = false
    ActiveJob::Base.queue_adapter = :test
    @previous_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache.lookup_store(:memory_store)
    HostStyleLocaleAroundAction.profile_locales.clear
    Thread.current[:publishable_locale_during_render] = nil
    Thread.current[:publishable_locale_during_saved_html] = nil
    Thread.current[:publishable_locale_after_render] = nil
    Thread.current[:publishable_locale_raise_on_render] = nil
    Thread.current[:publishable_host_style_locale] = true
  end

  teardown do
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = @previous_shell
    Rails.cache = @previous_cache
    HostStyleLocaleAroundAction.profile_locales.clear
    Thread.current[:publishable_locale_during_render] = nil
    Thread.current[:publishable_locale_during_saved_html] = nil
    Thread.current[:publishable_locale_after_render] = nil
    Thread.current[:publishable_locale_raise_on_render] = nil
    Thread.current[:publishable_host_style_locale] = nil
    Current.actor = nil if defined?(Current)
  end

  test "cacheable page with Accept-Language stays public and renders the default language with the shell off" do
    article = publish_article("Cacheable locale off", slug: "cacheable-locale-off")

    get article_path(article), headers: FRENCH

    assert_cacheable_default_language(article, "Cacheable locale off")
    assert_equal I18n.default_locale, Thread.current[:publishable_locale_during_render]
  end

  test "cacheable page with a query string stays public and renders the default language with the shell off" do
    article = publish_article("Cacheable locale query", slug: "cacheable-locale-query")

    get article_path(article), params: { ref: "share" }, headers: FRENCH

    assert_cacheable_default_language(article, "Cacheable locale query")
  end

  test "cacheable page with Accept-Language stays public and renders the default language with the shell on" do
    article = publish_article("Cacheable locale on", slug: "cacheable-locale-on")
    enable_shell!

    get article_path(article), headers: FRENCH

    assert_cacheable_default_language(article, "Cacheable locale on")
  end

  test "cacheable page with a query string stays public and renders the default language with the shell on" do
    article = publish_article("Cacheable locale on query", slug: "cacheable-locale-on-query")
    enable_shell!

    get article_path(article), params: { ref: "share" }, headers: FRENCH

    assert_cacheable_default_language(article, "Cacheable locale on query")
  end

  test "saved HTML captured on a cacheable visit is served in the default language" do
    article = publish_article("Saved locale article", slug: "saved-locale-article")
    path = article_path(article)

    get path, headers: FRENCH
    assert_cacheable_default_language(article, "Saved locale article")
    first_body = response.body

    Thread.current[:publishable_locale_during_saved_html] = nil
    get path, headers: FRENCH

    assert_response :success
    assert_equal first_body, response.body
    assert_includes cache_control, "public"
    assert_select "html[lang=en]"
    assert_select "title", text: /Saved locale article/
    refute_includes response.body, "Partager"
    assert_equal I18n.default_locale, Thread.current[:publishable_locale_during_saved_html]
  end

  test "rebuild_saved_html stores a default-language copy that a later French visit still serves" do
    article = publish_article("Rebuilt locale article", slug: "rebuilt-locale-article")
    path = article_path(article)

    get path, headers: FRENCH
    assert_cacheable_default_language(article, "Rebuilt locale article")

    RecordingStudioPublishable.rebuild_saved_html!(article.fetch(:parent))
    perform_enqueued_jobs only: RecordingStudioPublishable::SavedHtmlRebuildJob

    Thread.current[:publishable_locale_during_saved_html] = nil
    get path, headers: FRENCH

    assert_cacheable_default_language(article, "Rebuilt locale article")
    assert_equal I18n.default_locale, Thread.current[:publishable_locale_during_saved_html]
  end

  test "shell-on signed-out origin visit does not store visitor-locale HTML for the next public GET" do
    article = publish_article("Origin saved locale", slug: "origin-saved-locale")
    path = article_path(article)
    enable_shell!

    get path, params: { _origin: "1" }, headers: FRENCH

    assert_response :success
    assert_includes cache_control, "private"
    assert_includes cache_control, "no-store"
    assert_select "html[lang=fr]"
    assert_includes response.body, "Partager"

    get path, headers: FRENCH

    assert_cacheable_default_language(article, "Origin saved locale")
  end

  test "shell-on signed-out locale cookie does not store visitor-locale HTML for the next public GET" do
    article = publish_article("Cookie saved locale", slug: "cookie-saved-locale")
    path = article_path(article)
    enable_shell!

    cookies["recording_studio_locale"] = "fr"
    get path, headers: FRENCH

    assert_response :success
    assert_includes cache_control, "private"
    assert_includes cache_control, "no-store"
    assert_select "html[lang=fr]"
    assert_includes response.body, "Partager"

    cookies.delete("recording_studio_locale")
    get path, headers: FRENCH

    assert_cacheable_default_language(article, "Cookie saved locale")
  end

  test "a private page keeps the visitor locale" do
    page = publish_page("Private locale page", slug: "private-locale-page")

    get "/published/#{page.fetch(:publishable).id}/private-locale-page", headers: FRENCH

    assert_response :success
    assert_includes cache_control, "private"
    assert_includes cache_control, "no-store"
    assert_select "html[lang=fr]"
    assert_includes response.body, "Partager"
    refute_select "html[lang=en]"
  end

  test "locale is restored after a cacheable render and after the request" do
    article = publish_article("Locale restore", slug: "locale-restore")
    previous = I18n.locale

    get article_path(article), headers: FRENCH

    assert_response :success
    assert_equal I18n.default_locale, Thread.current[:publishable_locale_during_render]
    assert_equal "fr", Thread.current[:publishable_locale_after_render].to_s
    assert_equal previous, I18n.locale
  end

  test "locale is restored after the request when rendering raises" do
    article = publish_article("Locale raise", slug: "locale-raise")
    previous = I18n.locale
    Thread.current[:publishable_locale_raise_on_render] = true

    error = assert_raises(ArgumentError) do
      get article_path(article), headers: FRENCH
    end

    assert_equal "publishable locale render boom", error.message
    assert_equal I18n.default_locale, Thread.current[:publishable_locale_during_render]
    assert_equal previous, I18n.locale
  end

  test "a missing non-html template turns a cacheable decision private and restores locale" do
    article = publish_article("Locale json", slug: "locale-json")
    previous = I18n.locale

    get article_path(article), headers: FRENCH.merge("Accept" => "application/json")

    assert_response :not_acceptable
    assert_includes cache_control, "private"
    assert_includes cache_control, "no-store"
    assert_equal previous, I18n.locale
  end

  test "shell off keeps a default-policy page private when the locale cookie is present" do
    page = publish_page("Cookie private page", slug: "cookie-private-page")

    cookies["recording_studio_locale"] = "fr"
    get "/published/#{page.fetch(:publishable).id}/cookie-private-page"

    assert_response :success
    assert_includes cache_control, "private"
    assert_includes cache_control, "no-store"
    assert_select "html[lang=fr]"
  end

  test "shell off can keep an opted-in page public with the locale cookie and still render the default language" do
    article = publish_article("Cookie public article", slug: "cookie-public-article")

    cookies["recording_studio_locale"] = "fr"
    get article_path(article)

    assert_cacheable_default_language(article, "Cookie public article")
  end

  private

  def assert_cacheable_default_language(article, title)
    assert_response :success
    assert_includes cache_control, "public"
    refute_includes cache_control, "private"
    assert_select "html[lang=en]"
    refute_select "html[lang=fr]"
    assert_select "title", text: /#{Regexp.escape(title)}/
    refute_includes response.body, "Partager"
    assert_includes response.body, article_path(article)
  end

  def enable_shell!
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = true
  end

  def publish_page(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Locale workspace #{slug}"))
    parent = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: title),
      parent_recording: root
    )
    publishable = publish(parent, slug: slug)
    { root: root, parent: parent, publishable: publishable }
  end

  def publish_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Locale workspace #{slug}"))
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

  def article_path(article)
    "/blogs/#{article.fetch(:publishable).id}/#{article.fetch(:publishable).recordable.slug}"
  end

  def cache_control
    response.headers["Cache-Control"].to_s
  end
end
