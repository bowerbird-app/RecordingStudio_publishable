# frozen_string_literal: true

require "test_helper"

class CustomerI18nTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  TEST_PASSWORD = "Password"

  setup do
    @user = User.find_or_create_by!(email: "i18n-admin@example.com") do |user|
      user.password = TEST_PASSWORD
      user.password_confirmation = TEST_PASSWORD
    end

    sign_in @user
    @root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "I18n Workspace"))
    grant_edit_access!(@root)
    @recording = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: "Launch Checklist"),
      parent_recording: @root
    )
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: @recording,
      actor: @user,
      attributes: { slug: "launch-checklist", status: "draft" }
    ).value!
  end

  test "language selector sits in the dummy nav left of the workspace switcher" do
    get "/"

    assert_response :success
    assert_select "form[action='/recording_studio_internationalization/locale']"
    assert_includes response.body, "English"
    assert_includes response.body, "Français"
    assert_select "html[lang='en']"
    assert_select "html[data-theme=rounded]"

    language_at = response.body.index("dummy-language-selector")
    switcher_at = response.body.index("I18n Workspace")
    assert language_at, "expected a language selector in the nav"
    assert switcher_at, "expected a workspace switcher in the nav"
    assert_includes response.body, "flat-pack--button-dropdown"
    assert language_at < switcher_at, "language selector should sit left of the workspace switcher"
  end

  test "publish flow stays English by default" do
    get recording_studio_publishable.edit_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_select "html[lang='en']"
    assert_includes response.body, "Publish"
    assert_includes response.body, "Preview"
    assert_includes response.body, "See it before it goes live."
    assert_includes response.body, "Schedule"
    assert_includes response.body, "Pick when this goes live."
    assert_includes response.body, "SEO"
    assert_includes response.body, "Social"
    assert_includes response.body, "Launch Checklist"
    assert_includes response.body, "Publish now"
    assert_no_language_selector

    get recording_studio_publishable.schedule_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_includes response.body, "Publish at"
    assert_includes response.body, "Time zone"
    assert_includes response.body, "Save"
    assert_no_language_selector

    get recording_studio_publishable.search_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_includes response.body, "Leave blank to use the page name."
    assert_includes response.body, "Canonical URL"
    assert_includes response.body, "Advanced"
    assert_no_language_selector

    get recording_studio_publishable.social_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_includes response.body, "Social title"
    assert_includes response.body, "Upload Photo"
    assert_no_language_selector

    get recording_studio_publishable.preview_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_no_language_selector
  end

  test "dummy French locale renders publish flow copy" do
    switch_to_french

    get recording_studio_publishable.edit_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_select "html[lang='fr']"
    assert_includes response.body, "Publier"
    assert_includes response.body, "Aperçu"
    assert_includes response.body, "Voir avant la mise en ligne."
    assert_includes response.body, "Horaires"
    assert_includes response.body, "Choisissez quand ça passe en ligne."
    assert_includes response.body, "Publier maintenant"
    refute_includes response.body, "See it before it goes live."
    refute_includes response.body, "Pick when this goes live."
    assert_includes response.body, "Launch Checklist"
    assert_no_language_selector

    get recording_studio_publishable.schedule_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_includes response.body, "Publier le"
    assert_includes response.body, "Fuseau horaire"
    assert_includes response.body, "Enregistrer"
    assert_includes response.body, 'data-publishable-schedule-never-label-value="Jamais"'
    refute_includes response.body, "Time zone"
    assert_no_language_selector

    get recording_studio_publishable.search_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_includes response.body, "Laissez vide pour utiliser le nom de la page."
    assert_includes response.body, "URL canonique"
    assert_includes response.body, "Avancé"
    refute_includes response.body, "Canonical URL"
    assert_includes response.body, "0/60 characters"
    refute_includes response.body, "0 / 60 caractères"
    assert_no_language_selector

    get recording_studio_publishable.social_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_includes response.body, "Titre social"
    assert_includes response.body, "Envoyer une photo"
    refute_includes response.body, "Upload Photo"
    assert_includes response.body, "0/70 characters"
    refute_includes response.body, "0 / 70 caractères"
    assert_no_language_selector
  end

  test "edit button label override still wins over French locale" do
    recording = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: "No publishable yet"),
      parent_recording: @root
    )

    I18n.with_locale(:fr) do
      default_html = ApplicationController.render(
        RecordingStudioPublishable::EditButtonComponent.new(recording: recording),
        layout: false
      )
      override_html = ApplicationController.render(
        RecordingStudioPublishable::EditButtonComponent.new(recording: recording, label: "Host label"),
        layout: false
      )

      assert_includes default_html, "Modifier"
      refute_includes default_html, "Host label"
      assert_includes override_html, "Host label"
      refute_includes override_html, "Modifier"
    end
  end

  test "host locale fixture appended last wins on a real preview page" do
    override_path = Rails.root.join("test/locales/host_override.en.yml")
    previous_load_path = I18n.load_path.dup

    assert_path_exists override_path, "expected test-only host override under test/dummy/test/locales/"
    refute_includes override_path.to_s, "/config/locales/"

    I18n.load_path = previous_load_path + [override_path.to_s]
    I18n.reload!

    assert_equal "Host preview", I18n.t("recording_studio.publishable.preview.badge")

    get recording_studio_publishable.preview_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_includes response.body, "Host preview"
    refute_includes response.body, ">Preview<"
    assert_includes response.body, "Launch Checklist"
  ensure
    I18n.load_path = previous_load_path if previous_load_path
    I18n.reload!
  end

  test "summary card empty state renders gem English copy" do
    recording = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: "No publishable yet"),
      parent_recording: @root
    )

    html = ApplicationController.render(
      partial: "recording_studio_publishable/components/summary_card",
      locals: { recording: recording }
    )

    assert_includes html, "Summary"
    assert_includes html, "Current public metadata for this recording."
    assert_includes html,
                    "A publishable child recording will be created the first time someone opens the edit screen."
  end

  test "summary card English labels keep colon outside the translation" do
    html = ApplicationController.render(
      partial: "recording_studio_publishable/components/summary_card",
      locals: { recording: @recording }
    )

    assert_includes html, "<strong>Slug:</strong>"
    assert_includes html, "<strong>Canonical path:</strong>"
    assert_includes html, "<strong>Publish window:</strong>"
    assert_includes html, "<strong>SEO title:</strong>"
  end

  test "published fallback English labels keep colon outside the translation" do
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: @recording,
      actor: @user,
      attributes: {
        slug: "launch-checklist",
        status: "published",
        canonical_url: "https://example.test/launch",
        social_title: "Share launch",
        social_description: "Card line."
      }
    ).value!

    publishable_recording = @recording.reload.publishable_child_recording
    publishable = publishable_recording.recordable
    html = ApplicationController.render(
      template: "recording_studio_publishable/published/show",
      layout: false,
      assigns: {
        publishable_recording: publishable_recording,
        publishable: publishable,
        parent_recording: @recording,
        parent_recordable: @recording.recordable
      }
    )

    assert_includes html, "<strong>Parent recordable:</strong>"
    assert_includes html, "<strong>Current title:</strong>"
    assert_includes html, "<strong>Canonical URL:</strong>"
    assert_includes html, "<strong>Social card:</strong>"
  end

  test "publish success and the public page hide the language selector" do
    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: @recording.id,
      transition: "publish"
    )
    follow_redirect!

    assert_response :success
    assert_includes response.body, "Published!"
    assert_no_language_selector

    get @recording.reload.publishable_public_path

    assert_response :success
    assert_select "html[lang='en']"
    assert_no_language_selector
  end

  test "french locale still translates the publish hub without the language selector" do
    switch_to_french

    get recording_studio_publishable.edit_recording_publishable_path(recording_id: @recording.id)

    assert_response :success
    assert_select "html[lang='fr']"
    assert_includes response.body, "Publier"
    refute_includes response.body, "See it before it goes live."
    assert_no_language_selector
  end

  private

  def assert_no_language_selector
    assert_select "select[name=locale]", count: 0
    assert_select "form[action='/recording_studio_internationalization/locale']", count: 0
    refute_includes response.body, "Change language"
    refute_includes response.body, "dummy-language-selector"
  end

  def switch_to_french
    patch "/recording_studio_internationalization/locale", params: { locale: "fr", return_to: "/" }
    follow_redirect!
  end

  def grant_edit_access!(root_recording)
    result = RecordingStudioAccessible.bootstrap_owner_access!(
      recording: root_recording,
      actor: @user
    )
    result.respond_to?(:value!) ? result.value! : result
  end
end
