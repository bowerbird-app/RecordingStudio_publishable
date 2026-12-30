# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../test_helper"
require_relative "../dummy/config/environment"
require "devise/test/integration_helpers"
require "rails/test_help"
require "securerandom"

module FlashPlantProbe
  def plant_publishable_shell_flash
    return unless params[:plant_publishable_flash].present?

    flash[:notice] = params[:plant_publishable_flash]
  end
end

HomeController.prepend(FlashPlantProbe)
HomeController.before_action :plant_publishable_shell_flash

unless defined?(ViewerProfileLocale)
  module ViewerProfileLocale
    def self.locales
      @locales ||= {}
    end

    def locale
      ViewerProfileLocale.locales[id]
    end
  end
end

User.include(ViewerProfileLocale) unless User < ViewerProfileLocale

module InnerRendererShellProbe
  def show
    return super unless Thread.current[:publishable_inner_shell_probe]

    user = current_user
    @inner_viewer_email = user.email if user.respond_to?(:email)
    Current.actor = user if user
    @inner_actor_email = Current.actor.email if Current.actor.respond_to?(:email)
    Thread.current[:publishable_inner_user] = user
  end
end

module PublishedShellRenderProbe
  def render_public_template(template, layout)
    Thread.current[:publishable_inner_actor_after] = Current.actor if Thread.current[:publishable_inner_shell_probe]
    super
  end
end

ArticlesController.prepend(InnerRendererShellProbe)
RecordingStudioPublishable::PublishedController.prepend(PublishedShellRenderProbe)

class PublishedAnonymousShellTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  TEST_PASSWORD = "PublishableShellPassword!2026"

  setup do
    @previous_shell = RecordingStudioPublishable.configuration.edge_cache_signed_in_shell
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = false
    RecordingStudioCache.reset_configuration!
  end

  teardown do
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = @previous_shell
    RecordingStudioCache.reset_configuration!
    ViewerProfileLocale.locales.clear
    Thread.current[:publishable_inner_shell_probe] = nil
    Thread.current[:publishable_inner_user] = nil
    Thread.current[:publishable_inner_actor_after] = nil
  end

  test "phase 1 default still personalizes a signed-in public article" do
    article = publish_article("Phase one shell", slug: "phase-one-shell")
    sign_in_editor

    with_forgery_protection do
      get article_path(article)
    end

    assert_response :success
    assert_includes cache_control, "public"
    assert_includes response.body, "Phase one shell"
    refute_includes response.body, "data-controller=\"publishable-hydrate\""
    refute_includes response.body, "data-publishable-hydrate-slot"
  end

  test "phase 2 signed-in get serves the anonymous shell with public cache headers" do
    article = publish_article("Phase two shell", slug: "phase-two-shell")
    enable_shell!
    enable_edge_cache!
    sign_in_editor

    with_forgery_protection do
      get article_path(article)
    end

    assert_response :success
    assert_includes cache_control, "public"
    assert_includes cache_control, "s-maxage=300"
    assert_includes cache_tag, "rsc:rec:#{article.fetch(:parent).id}"
    refute_includes response.body, "csrf-token"
    refute_includes response.body, "csrf-param"
    refute_includes response.body, "Sign out"
    assert_includes response.body, "data-controller=\"publishable-hydrate\""
    assert_includes response.body, "data-publishable-hydrate-slot=\"article_actions\""
    assert_includes response.body, "/publishable_viewer/#{article.fetch(:publishable).id}"
    refute_set_cookie
  end

  test "inner renderer cannot leak current_user or Current.actor into the shell" do
    article = publish_article("Inner renderer shell", slug: "inner-renderer-shell")
    enable_shell!
    user = sign_in_editor
    Thread.current[:publishable_inner_shell_probe] = true

    get article_path(article)

    assert_response :success
    refute_includes response.body, user.email
    refute_includes response.body, "data-inner-viewer"
    refute_includes response.body, "data-inner-actor"
    assert_nil Thread.current[:publishable_inner_user]
    assert_nil Thread.current[:publishable_inner_actor_after]
  end

  test "pending session flash stays out of the cached shell and remains in session" do
    article = publish_article("Flash shell", slug: "flash-shell")
    enable_shell!
    sign_in_editor
    get "/", params: { plant_publishable_flash: "Secret signed-in flash" }

    get article_path(article)

    assert_response :success
    refute_includes response.body, "Secret signed-in flash"
    assert_equal "Secret signed-in flash", session_flash_notice
  end

  test "phase 2 remember cookie still serves the anonymous shell" do
    article = publish_article("Phase two remember", slug: "phase-two-remember")
    enable_shell!
    enable_edge_cache!
    remember_editor

    with_forgery_protection do
      get article_path(article)
    end

    assert_response :success
    assert_includes cache_control, "public"
    refute_includes response.body, "csrf-token"
    refute_includes response.body, "Sign out"
    assert_includes response.body, "data-controller=\"publishable-hydrate\""
    refute_set_cookie
  end

  test "phase 2 head request stays cacheable for a signed-in viewer" do
    article = publish_article("Phase two head", slug: "phase-two-head")
    enable_shell!
    enable_edge_cache!
    sign_in_editor

    head article_path(article)

    assert_response :success
    assert_includes cache_control, "public"
    refute_set_cookie
  end

  test "origin query bypasses the shell and stays private" do
    article = publish_article("Origin bypass", slug: "origin-bypass")
    enable_shell!
    enable_edge_cache!
    sign_in_editor

    with_forgery_protection do
      get article_path(article), params: { _origin: "1" }
    end

    assert_response :success
    assert_no_store
    assert_predicate cache_tag, :blank?
    assert_includes response.body, "csrf-token"
  end

  test "locale cookie bypasses the shell and stays private" do
    article = publish_article("Locale bypass", slug: "locale-bypass")
    enable_shell!
    enable_edge_cache!

    cookies["recording_studio_locale"] = "fr"
    get article_path(article)

    assert_response :success
    assert_no_store
    assert_predicate cache_tag, :blank?
    assert_select "html[lang='fr']"
  end

  test "anonymous shell renders the default locale despite Accept-Language and a signed-in profile" do
    article = publish_article("Shell default locale", slug: "shell-default-locale")
    enable_shell!
    user = sign_in_editor

    with_profile_locale(user, "fr") do
      get article_path(article), headers: { "Accept-Language" => "fr-FR,fr;q=0.9" }
    end

    assert_response :success
    assert_select "html[lang='en']"
    refute_select "html[lang='fr']"
  end

  test "private unpublished and missing pages stay no-store when the shell is on" do
    page = publish_page("Private shell", slug: "private-shell")
    draft = draft_article("Draft shell", slug: "draft-shell")
    enable_shell!
    enable_edge_cache!

    get "/published/#{page.fetch(:publishable).id}/private-shell"
    assert_response :success
    assert_no_store

    get "/blogs/#{draft.fetch(:publishable).id}/draft-shell"
    assert_response :not_found
    assert_no_store

    get "/published/#{SecureRandom.uuid}/missing-shell"
    assert_response :not_found
    assert_no_store
  end

  test "grant gated hook returning nil stays private when the shell is on" do
    article = publish_article("Grant shell", slug: "grant-shell")
    enable_shell!
    enable_edge_cache!

    with_article_http_cache(->(_request) {}) do
      get article_path(article)
    end

    assert_response :success
    assert_no_store
  end

  test "phase 2 omits csrf on a private page shell and still hydrates" do
    page = publish_page("Private hydrate", slug: "private-hydrate")
    enable_shell!

    with_forgery_protection do
      get "/published/#{page.fetch(:publishable).id}/private-hydrate"
    end

    assert_response :success
    assert_no_store
    refute_includes response.body, "csrf-token"
    assert_includes response.body, "data-controller=\"publishable-hydrate\""
  end

  private

  def enable_shell!
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = true
  end

  def enable_edge_cache!
    RecordingStudioCache.configure do |config|
      config.edge_cache.enabled = true
    end
  end

  def publish_page(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Shell workspace #{slug}"))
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
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Shell workspace #{slug}"))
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

  def publish(parent, slug:)
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent,
      attributes: { slug: slug, status: "published" }
    ).value!
  end

  def article_path(article)
    "/blogs/#{article.fetch(:publishable).id}/#{article.fetch(:publishable).recordable.slug}"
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

  def assert_no_store
    assert_includes cache_control, "private"
    assert_includes cache_control, "no-store"
    refute_includes cache_control, "public"
  end

  def refute_set_cookie
    header = response.headers["Set-Cookie"]
    values = header.is_a?(Array) ? header : [header]
    assert values.all?(&:blank?), "expected no Set-Cookie, got #{header.inspect}"
  end

  def with_forgery_protection
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  def sign_in_editor
    email = "publishable-shell-#{SecureRandom.hex(4)}@example.com"
    user = User.create!(
      email: email,
      password: TEST_PASSWORD,
      password_confirmation: TEST_PASSWORD
    )
    sign_in user
    user
  end

  def with_profile_locale(user, locale)
    previous = ViewerProfileLocale.locales[user.id]
    ViewerProfileLocale.locales[user.id] = locale
    installed = install_missing_users_profile_api?
    yield
  ensure
    if previous
      ViewerProfileLocale.locales[user.id] = previous
    else
      ViewerProfileLocale.locales.delete(user.id)
    end
    remove_users_profile_api! if installed
  end

  def install_missing_users_profile_api?
    return false if users_profile_api?

    Object.const_set(:RecordingStudioUser, Module.new) unless defined?(RecordingStudioUser)
    RecordingStudioUser.define_singleton_method(:config) do
      @config ||= Struct.new(:additional_profile_attributes).new([:locale])
    end
    RecordingStudioUser.define_singleton_method(:profile_for) do |candidate|
      locale = candidate.locale if candidate.respond_to?(:locale)
      next if locale.blank?

      Struct.new(:additional_profile_attributes).new({ "locale" => locale.to_s })
    end
    RecordingStudioUser.define_singleton_method(:record_profile!) { |*| nil }
    true
  end

  def users_profile_api?
    defined?(RecordingStudioUser) &&
      RecordingStudioUser.respond_to?(:profile_for) &&
      RecordingStudioUser.respond_to?(:record_profile!) &&
      RecordingStudioUser.respond_to?(:config) &&
      RecordingStudioUser.config.additional_profile_attributes.include?(:locale)
  end

  def remove_users_profile_api!
    Object.send(:remove_const, :RecordingStudioUser) if defined?(RecordingStudioUser)
  end

  def session_flash_notice
    raw = session["flash"]
    flashes = raw["flashes"] if raw.respond_to?(:[])
    flashes["notice"] if flashes.respond_to?(:[])
  end

  def remember_editor
    email = "publishable-remember-#{SecureRandom.hex(4)}@example.com"
    user = User.create!(
      email: email,
      password: TEST_PASSWORD,
      password_confirmation: TEST_PASSWORD
    )
    post "/users/sign_in", params: { user: { email: email, password: TEST_PASSWORD, remember_me: "1" } }
    follow_redirect! if response.redirect?
    assert cookies["remember_user_token"].present?, "expected a remember cookie, got #{cookies.to_hash.inspect}"
    user
  end
end
