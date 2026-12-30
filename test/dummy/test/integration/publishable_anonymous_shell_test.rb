# frozen_string_literal: true

require "test_helper"
require "securerandom"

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

class PublishableAnonymousShellDummyTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  TEST_PASSWORD = "DummyShellPassword!2026"

  setup do
    @previous_shell = RecordingStudioPublishable.configuration.edge_cache_signed_in_shell
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = false
    RecordingStudioCache.reset_configuration!
  end

  teardown do
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = @previous_shell
    RecordingStudioCache.reset_configuration!
    ViewerProfileLocale.locales.clear
  end

  test "dummy mount exposes the viewer route outside published" do
    article = publish_article("Dummy viewer mount", slug: "dummy-viewer-mount")

    get "/publishable_viewer/#{article.fetch(:publishable).id}"

    assert_response :success
    assert_equal "private, no-store", response.headers["Cache-Control"]
    body = JSON.parse(response.body)
    assert_equal false, body["signed_in"]
  end

  test "enabled shell hides signed-in dummy chrome on a public article" do
    article = publish_article("Dummy shell article", slug: "dummy-shell-article")
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = true
    sign_in_editor

    with_forgery_protection do
      get "/blogs/#{article.fetch(:publishable).id}/dummy-shell-article"
    end

    assert_response :success
    refute_includes response.body, "csrf-token"
    refute_includes response.body, "Sign out"
    assert_select "[data-controller=publishable-hydrate]"
    assert_select "[data-publishable-hydrate-slot=article_actions]"
    assert_select "html[data-theme=rounded]"
    assert_select "html[lang=en]"
  end

  test "enabled shell keeps the default locale when Accept-Language asks for French" do
    article = publish_article("Dummy shell locale", slug: "dummy-shell-locale")
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = true
    user = sign_in_editor

    with_profile_locale(user, "fr") do
      get "/blogs/#{article.fetch(:publishable).id}/dummy-shell-locale",
          headers: { "Accept-Language" => "fr-FR,fr;q=0.9" }
    end

    assert_response :success
    assert_select "html[lang=en]"
    refute_select "html[lang=fr]"
  end

  test "origin query renders in the signed-in user's locale" do
    article = publish_article("Dummy origin locale", slug: "dummy-origin-locale")
    RecordingStudioPublishable.configuration.edge_cache_signed_in_shell = true
    user = sign_in_editor

    with_profile_locale(user, "fr") do
      get "/blogs/#{article.fetch(:publishable).id}/dummy-origin-locale", params: { _origin: "1" }
    end

    assert_response :success
    assert_includes response.headers["Cache-Control"].to_s, "no-store"
    assert_select "html[lang=fr]"
  end

  private

  def publish_article(title, slug:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Dummy shell #{slug}"))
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

  def with_forgery_protection
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  def sign_in_editor
    email = "dummy-shell-#{SecureRandom.hex(4)}@example.com"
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
end
