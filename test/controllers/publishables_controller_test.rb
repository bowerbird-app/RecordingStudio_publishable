# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../test_helper"
require_relative "../dummy/config/environment"

require "cgi"
require "nokogiri"
require "open3"
require "devise/test/integration_helpers"
require "rails/test_help"
require_relative "../support/flatpack_icon_assertions"

class PublishablesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include FlatpackIconAssertions

  TEST_PASSWORD = "PublishablesTestPassword!2026"

  setup do
    @original_close_url_resolver = RecordingStudioPublishable.configuration.management_close_url_resolver

    email = ENV.fetch("PUBLISHABLES_CONTROLLER_TEST_EMAIL", "publishables-test@example.com")
    @user = User.find_or_create_by!(email: email) do |user|
      user.password = TEST_PASSWORD
      user.password_confirmation = TEST_PASSWORD
    end

    sign_in @user
  end

  teardown do
    RecordingStudioPublishable.configuration.management_close_url_resolver = @original_close_url_resolver
  end

  test "publish transition shows the success page" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    patch recording_studio_publishable.transition_recording_publishable_path(recording_id: parent_recording.id,
                                                                             transition: "publish")

    assert_redirected_to recording_studio_publishable.publishable_success_path(recording_id: parent_recording.id)

    follow_redirect!

    assert_response :success
    assert_includes response.body, "Published!"
    assert_publish_line_waits_for_the_modal(response.body, "Published.")
    assert_includes response.body, "/live/#{parent_recording.id}"
    assert_includes response.body, "publishable-after-publish"
    assert_includes response.body, "Spring Release Notes"
    assert_select "select[name=locale]", count: 0
    refute_includes response.body, "Change language"
    assert_includes response.body, "Copy link"
    assert_includes response.body, "View"
    assert_includes response.body, "/blogs/#{parent_recording.publishable_child_recording.id}/spring-release-notes"
  end

  test "json preview returns not acceptable" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes", status: "draft" }
    ).value!

    get preview_path_for(parent_recording), headers: { "Accept" => "application/json" }

    assert_response :not_acceptable
  end

  test "preview shows the public template to an editor with noindex" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes", status: "draft" }
    ).value!

    get recording_studio_publishable.preview_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_includes response.body, "Spring Release Notes"
    assert_includes response.body, "Rendered through:"
    assert_includes response.body, '<meta name="robots" content="noindex,nofollow">'
    refute_includes response.body, '<link rel="canonical"'
    refute_includes response.body, 'name="twitter:title"'
    refute_includes response.body, 'property="og:type" content="article"'
    assert_includes response.body, "Preview"
    refute_includes response.body, "Sign out"
    refute_includes response.body, "?preview="
  end

  test "preview of a scheduled page is not the public url" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: {
        slug: "spring-release-notes",
        status: "published",
        publish_at: 2.days.from_now,
        time_zone: "UTC"
      }
    ).value!

    get recording_studio_publishable.preview_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_includes response.body, "Spring Release Notes"
    assert_includes response.body, '<meta name="robots" content="noindex,nofollow">'
    refute parent_recording.reload.current_publishable.currently_published?
  end

  test "preview does not render the recordable description" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    Article.where(id: parent_recording.recordable_id).update_all(excerpt: "zz-private-excerpt-9f3a")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: {
        slug: "spring-release-notes",
        status: "draft",
        seo_description: "Saved search line",
        social_description: "Saved card line"
      }
    ).value!

    get recording_studio_publishable.preview_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_includes response.body, '<meta name="robots" content="noindex,nofollow">'
    refute_includes response.body, "zz-private-excerpt-9f3a"
    refute_includes response.body, 'name="description"'
    refute_includes response.body, "og:description"
    refute_includes response.body, "twitter:description"
    refute_includes response.body, "Saved card line"
  end

  test "preview returns not found when logged out" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes", status: "draft" }
    ).value!
    sign_out @user

    get recording_studio_publishable.preview_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :not_found
  end

  test "preview shows the public template to a view-only person" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes", status: "draft" }
    ).value!
    viewer = User.find_or_create_by!(email: "publishables-viewer@example.com") do |user|
      user.password = TEST_PASSWORD
      user.password_confirmation = TEST_PASSWORD
    end
    RecordingStudioAccessible.grant_access(
      recording: parent_recording.root_recording,
      actor: viewer,
      role: :view,
      manager_actor: @user
    )
    sign_in viewer

    get recording_studio_publishable.preview_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_includes response.body, "Spring Release Notes"
    assert_includes response.body, '<meta name="robots" content="noindex,nofollow">'
    assert_includes response.body, "Preview"
  end

  test "owner preview of a never-published recording renders the draft" do
    parent_recording = unpublished_article(title: "Owner draft")

    assert_preview_creates_no_records(parent_recording) do
      assert_response :success
      assert_draft_preview(parent_recording)
    end
  end

  test "editor preview of a never-published recording renders the draft" do
    parent_recording = unpublished_article(title: "Editor draft")
    sign_in person_with_role(parent_recording, email: "publishables-draft-editor@example.com", role: :edit)

    assert_preview_creates_no_records(parent_recording) do
      assert_response :success
      assert_draft_preview(parent_recording)
    end
  end

  test "admin preview of a never-published recording renders the draft" do
    parent_recording = unpublished_article(title: "Admin draft")
    sign_in person_with_role(parent_recording, email: "publishables-draft-admin@example.com", role: :admin)

    assert_preview_creates_no_records(parent_recording) do
      assert_response :success
      assert_draft_preview(parent_recording)
    end
  end

  test "view-only preview of a never-published recording is not found" do
    parent_recording = unpublished_article(title: "View only draft")
    sign_in person_with_role(parent_recording, email: "publishables-draft-viewer@example.com", role: :view)

    assert_preview_creates_no_records(parent_recording) do
      assert_response :not_found
    end
  end

  test "signed-out preview of a never-published recording is not found" do
    parent_recording = unpublished_article(title: "Signed out draft")
    sign_out @user

    assert_preview_creates_no_records(parent_recording) do
      assert_response :not_found
    end
  end

  test "json publish omits warnings when nothing is registered" do
    parent_recording = build_publishable_parent(title: "Json Publish Page")

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish"
    ), as: :json

    assert_response :success
    body = JSON.parse(response.body)
    assert_equal "published", body.fetch("status")
    assert_equal true, body.fetch("just_published")
    refute body.key?("warnings")
  end

  test "json publish includes warnings when the callback returns strings" do
    parent_recording = build_publishable_parent(title: "Json Warn Page")

    with_warnings_for(lambda { |recording:, action:|
      ["#{recording.recordable_type} #{action} is hidden until the embargo lifts."]
    }) do
      patch recording_studio_publishable.transition_recording_publishable_path(
        recording_id: parent_recording.id,
        transition: "publish"
      ), as: :json
    end

    assert_response :success
    body = JSON.parse(response.body)
    assert_equal "published", body.fetch("status")
    assert_equal ["Article publish is hidden until the embargo lifts."], body.fetch("warnings")
  end

  test "draft notice stays the stock string when nothing is registered" do
    parent_recording = build_publishable_parent(title: "Draft Notice Page")
    publish_parent_recording!(parent_recording)

    patch recording_studio_publishable.transition_recording_publishable_path(recording_id: parent_recording.id,
                                                                             transition: "draft")

    assert_redirected_to recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)
    follow_redirect!

    assert_response :success
    assert_includes response.body, "Publishable status updated"
    refute_includes response.body, "embargo"
  end

  test "draft notice appends warnings when the callback returns strings" do
    parent_recording = build_publishable_parent(title: "Draft Warn Page")
    publish_parent_recording!(parent_recording)

    with_warnings_for(->(**) { ["Hidden until the embargo lifts."] }) do
      patch recording_studio_publishable.transition_recording_publishable_path(recording_id: parent_recording.id,
                                                                               transition: "draft")
    end

    follow_redirect!

    assert_response :success
    assert_includes response.body, "Publishable status updated"
    assert_includes response.body, "Hidden until the embargo lifts."
  end

  test "inline html publish has no notice when nothing is registered" do
    parent_recording = build_publishable_parent(title: "Inline Quiet Page")

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1
    ), headers: { "HTTP_REFERER" => "http://www.example.com/" }

    assert_redirected_to "http://www.example.com/"
    assert_nil flash[:notice]
  end

  test "inline html publish sets notice when the callback returns strings" do
    parent_recording = build_publishable_parent(title: "Inline Warn Page")

    with_warnings_for(->(**) { ["Hidden until the embargo lifts."] }) do
      patch recording_studio_publishable.transition_recording_publishable_path(
        recording_id: parent_recording.id,
        transition: "publish",
        inline: 1
      ), headers: { "HTTP_REFERER" => "http://www.example.com/" }
    end

    assert_redirected_to "http://www.example.com/"
    assert_equal "Hidden until the embargo lifts.", flash[:notice]
  end

  test "turbo stream publish has no warning alert when nothing is registered" do
    parent_recording = build_publishable_parent(title: "Stream Quiet Page")

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1
    ), headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    refute_includes response.body, "embargo"
  end

  test "turbo stream publish shows warnings when the callback returns strings" do
    parent_recording = build_publishable_parent(title: "Stream Warn Page")

    with_warnings_for(->(**) { ["Hidden until the embargo lifts."] }) do
      patch recording_studio_publishable.transition_recording_publishable_path(
        recording_id: parent_recording.id,
        transition: "publish",
        inline: 1
      ), headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    assert_response :success
    assert_includes response.body, "Hidden until the embargo lifts."
    assert_includes response.body, "fp-toast-region"
    assert_includes response.body, "flat-pack--toast"
    assert_includes response.body, "toast-warning"
    refute_includes response.body, "publishable-quick-actions-alert"
  end

  test "publish success page has no warning when nothing is registered" do
    parent_recording = build_publishable_parent(title: "Success Quiet Page")

    patch recording_studio_publishable.transition_recording_publishable_path(recording_id: parent_recording.id,
                                                                             transition: "publish")
    follow_redirect!

    assert_response :success
    assert_includes response.body, "Published!"
    refute_includes response.body, "embargo"
  end

  test "publish success page shows warnings when the callback returns strings" do
    parent_recording = build_publishable_parent(title: "Success Warn Page")

    with_warnings_for(->(**) { ["Hidden until the embargo lifts."] }) do
      patch recording_studio_publishable.transition_recording_publishable_path(recording_id: parent_recording.id,
                                                                               transition: "publish")
    end
    follow_redirect!

    assert_response :success
    assert_includes response.body, "Published!"
    assert_includes response.body, "Hidden until the embargo lifts."
  end

  test "published to draft does not show the success page" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    publish_parent_recording!(parent_recording)

    patch recording_studio_publishable.transition_recording_publishable_path(recording_id: parent_recording.id,
                                                                             transition: "draft")

    assert_redirected_to recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)

    follow_redirect!

    assert_response :success
    refute_includes response.body, "Published!"
  end

  test "published to scheduled does not show the success page" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    publish_parent_recording!(parent_recording)

    patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id), params: {
      section: "schedule",
      publishable: {
        publish_at: 1.day.from_now.utc.strftime("%Y-%m-%dT%H:%M"),
        time_zone: "UTC"
      }
    }

    assert_redirected_to schedule_path_for(parent_recording)

    follow_redirect!

    assert_response :success
    refute_includes response.body, "Published!"
  end

  test "inline html publish stays on the referring page" do
    parent_recording = build_publishable_parent(title: "Inline Publish Page")

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1
    ), headers: { "HTTP_REFERER" => "http://www.example.com/" }

    assert_redirected_to "http://www.example.com/"
    follow_redirect!

    assert_response :success
    refute_includes response.body, "Published!"
    assert parent_recording.reload.current_publishable.currently_published?
  end

  test "inline html draft stays on the referring page" do
    parent_recording = build_publishable_parent(title: "Inline Draft Page")
    publish_parent_recording!(parent_recording)

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "draft",
      inline: 1
    ), headers: { "HTTP_REFERER" => "http://www.example.com/" }

    assert_redirected_to "http://www.example.com/"
    follow_redirect!

    assert_response :success
    refute_includes response.body, "Published!"
    assert parent_recording.reload.current_publishable.draft_state?
  end

  test "turbo stream publish updates the inner control and stays off the success page" do
    parent_recording = build_publishable_parent(title: "Stream Publish Page")

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1
    ), headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_targets parent_recording, :state, :menu_items
    refute_includes response.body, "publishable-quick-actions-alert"
    assert_publish_line_waits_for_the_modal(response.body, "Published.")
    assert_includes response.body, "publishable-after-publish"
    assert_includes response.body, "/live/#{parent_recording.id}"
    assert_includes response.body, "publishable-after-publish-screen"
    refute_includes response.body, "publishable-share-url-value"
    assert_only_after_publish_uses_a_single_target
    assert_includes CGI.unescapeHTML(response.body), "Published"
    assert_includes response.body, "Unpublish"
    assert_includes response.body, "View"
    assert_includes response.body, 'name="button_size"'
    assert_includes response.body, 'value="md"'
    refute_includes CGI.unescapeHTML(response.body), "It's live."
    refute_includes response.body, "Published!"
    assert parent_recording.reload.current_publishable.currently_published?
  end

  test "a turbo publish of a page opens the share sheet with the live url" do
    parent_recording = build_page_parent(title: "Share this page")

    patch turbo_publish_path(parent_recording), headers: turbo_headers

    assert_response :success
    assert_publish_line_waits_for_the_modal(response.body, "Published.")
    assert_includes response.body, "publishable-share-url-value"
    assert_includes response.body, public_url_for(parent_recording)
    assert_includes response.body, "publishable-after-publish"
    refute_includes response.body, "/live/"
    assert parent_recording.reload.currently_published?
  end

  test "a custom toast replaces the default line" do
    parent_recording = build_page_parent(title: "Custom toast page")

    with_after_publish(Page, toast: "It's up.", modal: :share) do
      patch turbo_publish_path(parent_recording), headers: turbo_headers
    end

    assert_response :success
    assert_publish_line_waits_for_the_modal(response.body, "It's up.")
    page = CGI.unescapeHTML(response.body)
    refute_includes page, "Published."
    assert_includes page, public_url_for(parent_recording)
  end

  test "a toast with no modal is shown immediately" do
    parent_recording = build_page_parent(title: "Toast only")

    with_after_publish(Page, toast: true, modal: false) do
      patch turbo_publish_path(parent_recording), headers: turbo_headers
    end

    assert_response :success
    assert_publish_line_is_live(response.body, "Published.")
    refute_includes response.body, "publishable-after-publish"
    assert parent_recording.reload.currently_published?
  end

  test "a type with no after-publish config stays quiet" do
    parent_recording = build_publishable_parent(title: "Quiet publish")

    without_after_publish(Article) do
      patch turbo_publish_path(parent_recording), headers: turbo_headers
    end

    assert_response :success
    refute_includes response.body, "fp-toast-region"
    refute_includes response.body, "publishable-after-publish"
    refute_includes response.body, "/live/"
    refute_includes response.body, "Published!"
    assert parent_recording.reload.currently_published?
  end

  test "publishing an already live page does not toast or open a modal" do
    parent_recording = build_publishable_parent(title: "Already live")
    publish_parent_recording!(parent_recording)
    calls = []

    with_modal_counter(Article, calls) do
      patch turbo_publish_path(parent_recording), headers: turbo_headers
    end

    assert_response :success
    assert_empty calls
    refute_includes response.body, "fp-toast-region"
    refute_includes response.body, "publishable-after-publish"
    refute_includes response.body, "/live/"
    assert_includes response.body, "Unpublish"
  end

  test "unpublish does not toast or open a modal" do
    parent_recording = build_publishable_parent(title: "Take it down")
    publish_parent_recording!(parent_recording)
    calls = []

    with_modal_counter(Article, calls) do
      patch turbo_publish_path(parent_recording, transition: "unpublish"), headers: turbo_headers
    end

    assert_response :success
    assert_empty calls
    refute_includes response.body, "Published."
    refute_includes response.body, "publishable-after-publish"
    refute_includes response.body, "/live/"
    assert parent_recording.reload.current_publishable.draft_state?
  end

  test "json republish reports just_published false and no public url field" do
    parent_recording = build_publishable_parent(title: "Json again")
    publish_parent_recording!(parent_recording)

    patch turbo_publish_path(parent_recording), as: :json

    assert_response :success
    body = JSON.parse(response.body)
    assert_equal false, body.fetch("just_published")
    refute body.key?("public_url")
    refute_includes response.body, "/live/"
  end

  test "a modal publish now closes the screen and opens the host modal" do
    parent_recording = build_publishable_parent(title: "Publish from the schedule")
    modal_id = screen_modal_id(parent_recording, "schedule")
    publish_at = 1.hour.ago.utc.strftime("%Y-%m-%dT%H:%M")
    calls = []

    with_modal_counter(Article, calls) do
      patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id),
            params: { section: "schedule", publishable: { publish_at: publish_at, time_zone: "UTC" } },
            headers: { "Turbo-Frame" => "#{modal_id}-screen" }
    end

    assert_response :success
    assert_equal [parent_recording], calls
    assert_includes response.body, %(action="flat_pack_modal_close")
    assert_includes response.body, %(target="#{modal_id}")
    assert_publish_line_waits_for_the_modal(response.body, "Published.")
    refute_includes response.body, "Saved."
    assert_includes response.body, "/live/#{parent_recording.id}"
    assert_includes response.body, %(publishable-after-publish-after-value="#{modal_id}")
    close_at = response.body.index("flat_pack_modal_close")
    open_at = response.body.index("publishable-after-publish-root")
    assert close_at < open_at
    assert parent_recording.reload.currently_published?
    refute parent_recording.scheduled_for_future?
  end

  test "a modal seo save does not toast a publish or open a modal" do
    parent_recording = build_publishable_parent(title: "Search only")
    publish_parent_recording!(parent_recording)
    modal_id = screen_modal_id(parent_recording, "search")
    calls = []

    with_modal_counter(Article, calls) do
      patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id),
            params: { section: "search", publishable: { seo_title: "Search title", slug: "search-only" } },
            headers: { "Turbo-Frame" => "#{modal_id}-screen" }
    end

    assert_response :success
    assert_empty calls
    assert_includes response.body, "Saved."
    refute_includes response.body, "Published."
    refute_includes response.body, "publishable-after-publish"
    refute_includes response.body, "/live/"
  end

  test "a host path that is not on this app is dropped" do
    parent_recording = build_publishable_parent(title: "Bad path")

    with_after_publish(Article, toast: true, modal: ->(_recording) { "https://evil.test/live" }) do
      patch turbo_publish_path(parent_recording), headers: turbo_headers
    end

    assert_response :success
    assert_includes response.body, "Published."
    refute_includes response.body, "evil.test"
    refute_includes response.body, "publishable-after-publish-screen"
    assert parent_recording.reload.currently_published?
  end

  test "a host callable that raises still publishes" do
    parent_recording = build_publishable_parent(title: "Callable blows up")

    with_after_publish(Article, toast: true, modal: ->(_recording) { raise "no path" }) do
      patch turbo_publish_path(parent_recording), headers: turbo_headers
    end

    assert_response :success
    assert_includes response.body, "Published."
    refute_includes response.body, "no path"
    refute_includes response.body, "publishable-after-publish-screen"
    assert parent_recording.reload.currently_published?
  end

  test "the celebration screen shows the live link and hides everything else" do
    parent_recording = build_publishable_parent(title: "Celebrate")
    publish_parent_recording!(parent_recording)
    url = public_url_for(parent_recording)

    get live_celebration_path(parent_recording)
    assert_response :success
    assert_includes CGI.unescapeHTML(response.body), "You're live!"
    assert_includes response.body, url

    get live_celebration_path(parent_recording),
        headers: { "Turbo-Frame" => "publishable-after-publish-screen" }
    assert_response :success
    assert_includes response.body, "publishable-after-publish-screen"
    assert_includes CGI.unescapeHTML(response.body), "You're live!"
    assert_includes response.body, url

    draft = build_publishable_parent(title: "Not yet")
    get live_celebration_path(draft)
    assert_response :not_found
    assert_empty response.body

    scheduled = build_publishable_parent(title: "Later")
    schedule_parent_recording!(scheduled)
    get live_celebration_path(scheduled)
    assert_response :not_found
    assert_empty response.body

    viewer = person_with_role(parent_recording, email: "publishables-celebrate-viewer@example.com", role: :view)
    sign_in viewer
    get live_celebration_path(parent_recording)
    assert_response :not_found
    assert_empty response.body
    refute_includes response.body, url
  end

  test "a failed turbo publish appends a toast with the error" do
    parent_recording = build_publishable_parent(title: "Toast Fail Page")
    log = StringIO.new
    previous_logger = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(log)
    error = RuntimeError.new("storage offline")
    error.set_backtrace(["update.rb:28:in `perform'", "base_service.rb:90:in `run'"])

    with_revise_raising(error) do
      patch recording_studio_publishable.transition_recording_publishable_path(
        recording_id: parent_recording.id,
        transition: "publish",
        inline: 1
      ), headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    assert_response :unprocessable_entity
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_includes response.body, "Please try again."
    assert_includes response.body, "publishable-notice"
    refute_includes response.body, "storage offline"
    assert_includes response.body, "fp-toast-region"
    assert_includes response.body, "flat-pack--toast"
    assert_includes response.body, "toast-danger"
    assert_includes response.body, %(action="append")
    assert_includes response.body, %(targets="body")
    refute_includes response.body, "publishable-quick-actions-alert"
    refute_includes response.body, "publishable-after-publish"
    refute_includes response.body, "/live/"
    assert_includes log.string, "RuntimeError"
    assert_includes log.string, "storage offline"
    assert_includes log.string, "update.rb:28"
    refute parent_recording.reload.current_publishable&.currently_published?
  ensure
    Rails.logger = previous_logger
  end

  test "turbo stream publish keeps a small host dropdown small" do
    parent_recording = build_publishable_parent(title: "Stream Size Page")

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1,
      button_size: "sm"
    ), headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    assert_includes response.body, 'name="button_size"'
    assert_includes response.body, 'value="sm"'
    controls = response.body.split('target="publishable-after-publish-root"').first
    refute_includes controls, "button-padding-y-md"
    refute_includes controls, "button-padding-y-sm"
    assert parent_recording.reload.current_publishable.currently_published?
  end

  test "turbo stream publish keeps host classes and state overrides" do
    parent_recording = build_publishable_parent(title: "Stream Style Page")
    states = { published: { style: "danger", icon: "bell" } }.to_json

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1,
      button_class: "host-publish-button",
      menu_class: "host-publish-menu",
      quick_actions_states: states
    ), headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    document = Nokogiri::HTML(response.body)
    state = document.at_css("span[data-style='danger']")
    icon = rendered_icon_node(state, "bell", variant: :solid)

    assert_equal "raised", state["data-press"]
    assert_equal "0 0 24 24", icon["viewbox"]
    assert_equal "currentColor", icon["fill"]
    assert_equal "success", icon["data-icon-style"]
    assert_equal "host-publish-button", document.at_css("input[name='button_class']")["value"]
    assert_equal "host-publish-menu", document.at_css("input[name='menu_class']")["value"]
    assert_includes document.at_css("input[name='quick_actions_states']")["value"], "bell"
    assert_only_after_publish_uses_a_single_target
    assert_targets parent_recording, :state
    assert parent_recording.reload.current_publishable.currently_published?
  end

  test "config defaults style the publish hub dropdown" do
    parent_recording = build_publishable_parent(title: "Hub Style Page")
    RecordingStudioPublishable.configuration.quick_actions_button_class = "config-publish-button"
    RecordingStudioPublishable.configuration.quick_actions_menu_class = "config-publish-menu"
    RecordingStudioPublishable.configuration.quick_actions_states = { draft: { style: :danger, icon: "bell" } }

    get recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    wrapper = Nokogiri::HTML(response.body).at_css("##{RecordingStudioPublishable::QuickActions::Component.wrapper_id(parent_recording)}")
    button = wrapper.at_css("button")
    menu = wrapper.at_css("[role='menu']")

    assert_includes button["class"], "config-publish-button"
    assert_equal "danger", button["data-fp-style"]
    rendered_icon_node(button, "bell")
    assert_includes menu["class"], "config-publish-menu"
  ensure
    RecordingStudioPublishable.configuration.quick_actions_button_class = nil
    RecordingStudioPublishable.configuration.quick_actions_menu_class = nil
    RecordingStudioPublishable.configuration.quick_actions_states = {}
  end

  test "turbo stream publish for a named list updates that list" do
    parent_recording = build_publishable_parent(title: "Stream List Page")

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1,
      quick_actions_name: "menu",
      quick_actions_renderer: "list"
    ), headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    assert_targets parent_recording, :list, :phone_list, :state, :menu_items
    assert_only_after_publish_uses_a_single_target
    refute_includes response.body, "publishable-quick-actions-alert"
    assert_includes CGI.unescapeHTML(response.body), "Published"
    document = Nokogiri::HTML(response.body)
    list_stream = document.css("turbo-stream").find do |node|
      node["targets"].to_s.include?("publishable-quick-actions-list")
    end
    list_html = list_stream.at_css("template").inner_html

    assert_equal "update", list_stream["action"]
    assert_includes list_html, "fp-menu-collapse__label"
    assert_includes list_html, "Published"
    assert_rendered_icon(list_html, "check-circle")
    refute_includes list_html, "publishable-quick-actions-alert"
    renderers = document.css("input[name='quick_actions_renderer']").map { |node| node["value"] }
    assert_includes renderers, "dropdown"
    assert_includes renderers, "list"
    assert_equal ["menu"], document.css("input[name='quick_actions_name']").map { |node| node["value"] }.uniq

    phone_selector = RecordingStudioPublishable::QuickActions::Presenter.targets_selector(parent_recording, :phone_list)
    phone_stream = document.css("turbo-stream").find { |node| node["targets"] == phone_selector }
    phone_html = phone_stream.at_css("template").inner_html
    wrapper = RecordingStudioPublishable::QuickActions::Presenter.wrapper_id(parent_recording, name: "menu")
    assert_includes phone_html, %(data-modal-id="#{wrapper}-dropdown-search")
    refute_includes phone_html, "#{wrapper}-list-search"
    assert_includes list_html, %(data-modal-id="#{wrapper}-list-search")
  end

  test "turbo stream publish still updates the control when reload is off" do
    parent_recording = build_publishable_parent(title: "Async stays put")

    patch turbo_publish_path(parent_recording), headers: turbo_headers.merge("HTTP_REFERER" => "http://www.example.com/press")

    assert_response :success
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    refute_includes response.body, %(action="refresh")
    assert_targets parent_recording, :state, :menu_items
    assert parent_recording.reload.current_publishable.currently_published?
  end

  test "a type reload refreshes the page after turbo publish" do
    parent_recording = build_page_parent(title: "Reload type page")

    with_reload(Page, true) do
      patch turbo_publish_path(parent_recording), headers: turbo_headers
    end

    assert_response :success
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_includes response.body, %(action="refresh")
    refute_includes response.body, %(targets=")
    assert_equal "1", flash[:publishable_just_published]
    assert parent_recording.reload.currently_published?
  end

  test "a component reload override refreshes even when the type stays async" do
    parent_recording = build_publishable_parent(title: "Reload override page")

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1,
      reload: 1
    ), headers: turbo_headers

    assert_response :success
    assert_includes response.body, %(action="refresh")
    assert_equal "1", flash[:publishable_just_published]
    assert parent_recording.reload.current_publishable.currently_published?
  end

  test "a component can keep the turbo update when the type asks to reload" do
    parent_recording = build_page_parent(title: "Stay async page")

    with_reload(Page, true) do
      patch recording_studio_publishable.transition_recording_publishable_path(
        recording_id: parent_recording.id,
        transition: "publish",
        inline: 1,
        reload: 0
      ), headers: turbo_headers
    end

    assert_response :success
    refute_includes response.body, %(action="refresh")
    assert_targets parent_recording, :state
    assert parent_recording.reload.currently_published?
  end

  test "reload unpublish refreshes and leaves a notice" do
    parent_recording = build_publishable_parent(title: "Reload unpublish page")
    publish_parent_recording!(parent_recording)

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "draft",
      inline: 1,
      reload: 1
    ), headers: turbo_headers

    assert_response :success
    assert_includes response.body, %(action="refresh")
    assert_equal "Publishable status updated", flash[:notice]
    assert parent_recording.reload.current_publishable.draft_state?
  end

  test "reload html publish redirects back to the host page" do
    parent_recording = build_publishable_parent(title: "Reload html page")

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1,
      reload: 1
    ), headers: { "HTTP_REFERER" => "http://www.example.com/" }

    assert_redirected_to "http://www.example.com/"
    follow_redirect!
    assert_response :success
    assert parent_recording.reload.current_publishable.currently_published?
  end

  test "a denied reload publish still toasts and does not refresh" do
    parent_recording = build_publishable_parent(title: "Reload denied page")
    gate = RecordingStudioPublishable::PublishGate::NAME
    check = "reload.paid_plan"
    RecordingStudio.register_gate(gate, check) do
      RecordingStudio::GateDecision.deny(reason: "Publishing is part of the paid plan.", code: :paid_plan)
    end

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1,
      reload: 1
    ), headers: turbo_headers

    assert_response :unprocessable_entity
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    refute_includes response.body, %(action="refresh")
    assert_includes response.body, "Publishing is part of the paid plan."
    refute parent_recording.reload.current_publishable&.currently_published?
  ensure
    RecordingStudio::Gates.unregister(gate, check)
  end

  test "a reload schedule modal save refreshes the host page" do
    parent_recording = build_publishable_parent(title: "Reload modal schedule")
    modal_id = screen_modal_id(parent_recording, "schedule")
    publish_at = 2.days.from_now.utc.strftime("%Y-%m-%dT%H:%M")

    patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id),
          params: {
            section: "schedule",
            reload: 1,
            publishable: { publish_at: publish_at, time_zone: "UTC" }
          },
          headers: { "Turbo-Frame" => "#{modal_id}-screen", "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    assert_includes response.body, %(action="refresh")
    refute_includes response.body, %(action="flat_pack_modal_close")
    assert_equal "Times saved.", flash[:notice]
    assert parent_recording.reload.current_publishable.scheduled_for_future?
  end

  test "a schedule modal save stays async when reload is off" do
    parent_recording = build_publishable_parent(title: "Async modal schedule")
    modal_id = screen_modal_id(parent_recording, "schedule")
    publish_at = 2.days.from_now.utc.strftime("%Y-%m-%dT%H:%M")

    patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id),
          params: {
            section: "schedule",
            reload: 0,
            publishable: { publish_at: publish_at, time_zone: "UTC" }
          },
          headers: { "Turbo-Frame" => "#{modal_id}-screen" }

    assert_response :success
    refute_includes response.body, %(action="refresh")
    assert_includes response.body, %(action="flat_pack_modal_close")
    assert parent_recording.reload.current_publishable.scheduled_for_future?
  end

  test "after a reload publish the host page still shows the after-publish modal" do
    parent_recording = build_page_parent(title: "Reload share page")

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "publish",
      inline: 1,
      reload: 1
    ), headers: turbo_headers

    assert_response :success
    follow_reload_of_home!

    assert_response :success
    assert_includes response.body, "publishable-after-publish"
    assert_includes response.body, "Published."
  end

  test "turbo stream draft updates the inner control with draft actions" do
    parent_recording = build_publishable_parent(title: "Stream Draft Page")
    publish_parent_recording!(parent_recording)

    patch recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: "draft",
      inline: 1
    ), headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_includes response.body, "Draft"
    assert_includes response.body, "Publish now"
    assert_includes response.body, "Schedule"
    assert_includes response.body, "Preview"
    refute_includes response.body, "Back to a draft."
    refute_includes response.body, "Published!"
    assert parent_recording.reload.current_publishable.draft_state?
  end

  test "direct success page access redirects back to edit" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    get recording_studio_publishable.publishable_success_path(recording_id: parent_recording.id)

    assert_redirected_to recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)
  end

  test "edit and success pages use configured page nav close url" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    RecordingStudioPublishable.configuration.management_close_url_resolver = lambda do |recording:, **|
      "/workspace/#{recording.id}"
    end

    get recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)
    assert_response :success
    assert_includes response.body, "/workspace/#{parent_recording.id}"

    patch recording_studio_publishable.transition_recording_publishable_path(recording_id: parent_recording.id,
                                                                             transition: "publish")
    follow_redirect!

    assert_response :success
    assert_includes response.body, "/workspace/#{parent_recording.id}"
  end

  test "hub lists publish jobs and quick actions without job fields" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    get recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_equal %w[Preview Schedule SEO Social], hub_list_titles
    assert_includes response.body, "See it before it goes live."
    assert_includes response.body, preview_path_for(parent_recording)
    assert_includes response.body, "Schedule"
    assert_includes response.body, "SEO"
    assert_includes response.body, "Social"
    assert_includes response.body, "Pick when this goes live."
    assert_includes response.body, "How this shows up in search."
    assert_includes response.body, "How this looks when someone shares it."
    assert_includes response.body, RecordingStudioPublishable::QuickActions::Component.wrapper_id(parent_recording)
    assert_includes response.body, "Publish now"
    assert_includes response.body, schedule_path_for(parent_recording)
    assert_includes response.body, search_path_for(parent_recording)
    assert_includes response.body, social_path_for(parent_recording)
    refute_includes response.body, "datetime-local"
    refute_includes response.body, "Title in search"
    refute_includes response.body, "publishable[canonical_url]"
    refute_includes response.body, "publishable[social_title]"
    assert_includes response.body, "w-full max-w-xl"
    refute_includes response.body, "mx-auto flex w-full max-w-xl"
    assert_select ".fp-card.border .flat-pack-list", count: 1
  end

  test "published hub lists View first at the live url" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    publish_parent_recording!(parent_recording)

    get recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_equal %w[View Schedule SEO Social], hub_list_titles
    assert_includes response.body, "See it live."
    child = parent_recording.publishable_child_recording
    assert child
    assert_includes response.body, child.id.to_s
    refute_includes Nokogiri::HTML(response.body).at_css("[role=listitem] a")["href"], "preview"
  end

  test "scheduled hub lists Preview first" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes", status: "published", publish_at: 2.days.from_now }
    ).value!

    get recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_equal %w[Preview Schedule SEO Social], hub_list_titles
    assert_includes response.body, preview_path_for(parent_recording)
  end

  test "schedule page has times and not search or social fields" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    get recording_studio_publishable.schedule_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_includes response.body, "Pick when this goes live."
    assert_includes response.body, "flex w-full max-w-xl"
    refute_includes response.body, "mx-auto flex w-full max-w-xl"
    assert_includes response.body, 'type="datetime-local" name="publishable[publish_at]"'
    assert_includes response.body, 'type="datetime-local" name="publishable[unpublish_at]"'
    refute_includes response.body, "Title in search"
    refute_includes response.body, "data-publishable-social-image-picker"
    refute_includes response.body, "Select social image"
  end

  test "schedule page wires the schedule controller and has no inline script" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    get recording_studio_publishable.schedule_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    schedule = Nokogiri::HTML(response.body).at_css("[data-controller='publishable-schedule']")
    assert schedule
    assert_equal "Never", schedule["data-publishable-schedule-never-label-value"]
    assert_empty schedule.css("script")

    unpublish = schedule.at_css('input[name="publishable[unpublish_at]"]')
    assert_equal "unpublishAt", unpublish["data-publishable-schedule-target"]
    assert_equal "datetime-local", unpublish["type"]

    time_zone = schedule.at_css('select[name="publishable[time_zone]"]')
    assert_equal "timeZone", time_zone["data-publishable-schedule-target"]

    refute_includes response.body, "<script>"
    refute_includes response.body, "initializePublishableTimeZoneDefault"
    refute_includes response.body, "initializeUnpublishNeverDisplay"
  end

  test "search page has listing fields and not times or social image" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    get recording_studio_publishable.search_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_includes response.body, "SEO"
    assert_includes response.body, "publishable[slug]"
    assert_includes response.body, "publishable[canonical_url]"
    assert_includes response.body, "publishable[meta_robots]"
    assert_includes response.body, "Canonical URL"
    assert_includes response.body, "Advanced"
    assert_includes response.body, "flat-pack--collapse"
    assert_includes response.body, "The preferred URL for this page."
    refute_includes response.body, "Search listing"
    refute_includes response.body, "Title in search"
    refute_includes response.body, "Description in search"
    refute_includes response.body, "Hide from search"
    refute_includes response.body, "Original URL"
    refute_includes response.body, "Keep this out of search engines"
    assert_includes response.body, "Ask search engines not to index this page. It stays live."
    labels = Nokogiri::HTML(response.body).css("form label").map { |node| node.text.gsub(/\s+/, " ").strip }
    title_index = labels.index { |text| text == "Title" }
    slug_index = labels.index { |text| text.include?("Slug") }
    description_index = labels.index { |text| text == "Description" }
    noindex_index = labels.index { |text| text == "noindex" }
    canonical_index = labels.index { |text| text.include?("Canonical URL") }
    assert title_index
    assert slug_index
    assert description_index
    assert noindex_index
    assert canonical_index
    assert title_index < slug_index
    assert slug_index < description_index
    assert description_index < noindex_index
    assert noindex_index < canonical_index
    html = Nokogiri::HTML(response.body)
    collapse = html.at_css('[data-controller="flat-pack--collapse"]')
    assert collapse
    assert_equal "false", collapse["data-flat-pack--collapse-open-value"]
    content = collapse.at_css('[data-flat-pack--collapse-target="content"]')
    checkbox = content.at_css('input[type="checkbox"][name="publishable[meta_robots]"]')
    assert checkbox
    assert_equal "noindex,follow", checkbox["value"]
    refute checkbox["checked"]
    assert content.at_css('input[name="publishable[canonical_url]"]')
    refute_includes response.body, "datetime-local"
    refute_includes response.body, "data-publishable-social-image-picker"
    refute_includes response.body, "Select social image"
    refute_includes response.body, "Show this page in search"
    refute_includes response.body, "data-publishable-title-counter"
    refute_includes response.body, "data-publishable-character-count-template"
    refute_includes response.body, "initializePublishableTitleCounters"
    assert_includes response.body, 'id="publishable-seo-title-input"'
    assert_includes response.body, 'maxlength="60"'
    assert_includes response.body, "0/60 characters"
    html = Nokogiri::HTML(response.body)
    title_input = html.at_css("#publishable-seo-title-input")
    assert title_input
    wrapper = title_input.ancestors.find { |node| node["data-controller"].to_s.include?("flat-pack--text-input") }
    assert wrapper
    assert_equal "true", wrapper["data-flat-pack--text-input-character-count-enabled-value"]
    assert_equal "60", wrapper["data-flat-pack--text-input-max-characters-value"]
  end

  test "search page opens advanced when canonical url is set" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes", canonical_url: "https://example.test/old-launch" }
    ).value!

    get recording_studio_publishable.search_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_includes response.body, "https://example.test/old-launch"
    collapse = Nokogiri::HTML(response.body).at_css('[data-controller="flat-pack--collapse"]')
    assert collapse
    assert_equal "true", collapse["data-flat-pack--collapse-open-value"]
  end

  test "search page opens advanced when noindex is set" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes", meta_robots: "noindex,follow" }
    ).value!

    get recording_studio_publishable.search_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    collapse = Nokogiri::HTML(response.body).at_css('[data-controller="flat-pack--collapse"]')
    assert collapse
    assert_equal "true", collapse["data-flat-pack--collapse-open-value"]
    checkbox = collapse.at_css('input[type="checkbox"][name="publishable[meta_robots]"]')
    assert checkbox
    assert checkbox["checked"]
  end

  test "social page has preview fields and not times" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    get recording_studio_publishable.social_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_includes response.body, "Social title"
    assert_includes response.body, "How this looks when someone shares it."
    assert_includes response.body, "publishable[social_title]"
    assert_includes response.body, "data-publishable-social-image-picker"
    assert_includes response.body, "Select social image"
    refute_includes response.body, "datetime-local"
    refute_includes response.body, "data-publishable-title-counter"
    refute_includes response.body, "data-publishable-character-count-template"
    refute_includes response.body, "initializePublishableTitleCounters"
    assert_includes response.body, "recording-studio-attachable--attachment-image-picker:selected"
    assert_includes response.body, 'id="publishable-social-title-input"'
    assert_includes response.body, 'maxlength="70"'
    assert_includes response.body, "0/70 characters"
    html = Nokogiri::HTML(response.body)
    title_input = html.at_css("#publishable-social-title-input")
    assert title_input
    wrapper = title_input.ancestors.find { |node| node["data-controller"].to_s.include?("flat-pack--text-input") }
    assert wrapper
    assert_equal "true", wrapper["data-flat-pack--text-input-character-count-enabled-value"]
    assert_equal "70", wrapper["data-flat-pack--text-input-max-characters-value"]
  end

  test "social form does not reference rails active storage routes" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes" }
    ).value!
    attachment_recording = create_social_image_attachment!(publishable_recording)
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: {
        slug: "spring-release-notes",
        social_image_attachment_recording_id: attachment_recording.id
      }
    ).value!

    get social_path_for(parent_recording)

    assert_response :success
    direct_upload_path = recording_studio_attachable.recording_direct_uploads_path(publishable_recording)
    preview_path = recording_studio_attachable.attachment_preview_file_path(
      attachment_recording,
      variant_name: :social_share
    )
    assert_includes response.body, %(direct-upload-url-value="#{direct_upload_path}")
    assert_includes response.body, %(src="#{preview_path}")
    refute_includes response.body, "/rails/active_storage/direct_uploads"
    refute_includes response.body, "/rails/active_storage/blobs"
  end

  test "social page renders when active storage routes are not drawn" do
    if ENV["ACTIVE_STORAGE_DRAW_ROUTES"] == "false"
      paths = Rails.application.routes.routes.map { |route| route.path.spec.to_s }
      assert(paths.none? { |path| path.include?("/rails/active_storage") })

      parent_recording = build_publishable_parent(title: "Spring Release Notes")

      get social_path_for(parent_recording)

      assert_response :success
      publishable_recording = parent_recording.reload.publishable_child_recording
      assert_includes response.body, recording_studio_attachable.recording_direct_uploads_path(publishable_recording)
      refute_includes response.body, "/rails/active_storage/direct_uploads"
      refute_includes response.body, "/rails/active_storage/blobs"
      return
    end

    env = ENV.to_h.merge(
      "ACTIVE_STORAGE_DRAW_ROUTES" => "false",
      "DISABLE_SIMPLECOV" => "true",
      "PUBLISHABLES_CONTROLLER_TEST_EMAIL" => "publishables-routes-off@example.com"
    )
    load_path = File.expand_path("..", __dir__)
    output, status = Open3.capture2e(
      env,
      RbConfig.ruby,
      "-I#{load_path}",
      __FILE__,
      "-i",
      "test_social_page_renders_when_active_storage_routes_are_not_drawn"
    )

    assert_predicate status, :success?, output
  end

  test "search title counter shows a stored value past the limit" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    over_limit = "x" * 73
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes", seo_title: over_limit }
    ).value!

    get recording_studio_publishable.search_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_includes response.body, "73/60 characters"
    refute_includes response.body, "73 / 60 characters"
    input = Nokogiri::HTML(response.body).at_css("#publishable-seo-title-input")
    assert_equal over_limit, input["value"]
    assert_equal "60", input["maxlength"]
  end

  test "social title counter shows a stored value past the limit" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    over_limit = "y" * 83
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes", social_title: over_limit }
    ).value!

    get recording_studio_publishable.social_recording_publishable_path(recording_id: parent_recording.id)

    assert_response :success
    assert_includes response.body, "83/70 characters"
    refute_includes response.body, "83 / 70 characters"
    input = Nokogiri::HTML(response.body).at_css("#publishable-social-title-input")
    assert_equal over_limit, input["value"]
    assert_equal "70", input["maxlength"]
  end

  test "schedule save redirects to schedule and persists publish_at" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    publish_at = 2.days.from_now.utc.strftime("%Y-%m-%dT%H:%M")

    patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id), params: {
      section: "schedule",
      publishable: {
        publish_at: publish_at,
        time_zone: "UTC"
      }
    }

    assert_redirected_to schedule_path_for(parent_recording)

    publishable = parent_recording.reload.current_publishable
    assert publishable.publish_at.present?
    assert_equal "published", publishable.status
    assert publishable.scheduled_for_future?

    follow_redirect!

    assert_response :success
    assert_includes response.body, "Times saved."
    refute_includes response.body, "Published!"
  end

  test "search save stays on search" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id), params: {
      section: "search",
      publishable: {
        slug: "spring-release-notes",
        canonical_url: "https://example.test/canonical",
        meta_robots: "noindex,follow"
      }
    }

    assert_redirected_to search_path_for(parent_recording)

    publishable = parent_recording.reload.current_publishable
    assert_equal "spring-release-notes", publishable.slug
    assert_equal "https://example.test/canonical", publishable.canonical_url
    assert_equal "noindex,follow", publishable.meta_robots

    follow_redirect!

    assert_response :success
    assert_includes response.body, "SEO saved."
    refute_includes response.body, "Published!"
    checkbox = Nokogiri::HTML(response.body).at_css('input[type="checkbox"][name="publishable[meta_robots]"]')
    assert checkbox
    assert checkbox["checked"]
  end

  test "search save ignores social fields" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id), params: {
      section: "search",
      publishable: {
        slug: "spring-release-notes",
        social_title: "should-not-save"
      }
    }

    assert_redirected_to search_path_for(parent_recording)
    assert_nil parent_recording.reload.current_publishable.social_title
  end

  test "social save stays on social" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id), params: {
      section: "social",
      publishable: {
        social_title: "Share this",
        social_description: "A line for the card."
      }
    }

    assert_redirected_to social_path_for(parent_recording)

    publishable = parent_recording.reload.current_publishable
    assert_equal "Share this", publishable.social_title
    assert_equal "A line for the card.", publishable.social_description

    follow_redirect!

    assert_response :success
    assert_includes response.body, "Social preview saved."
    refute_includes response.body, "Published!"
  end

  test "update without a section returns to the hub" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id), params: {
      publishable: { slug: "should-not-change" }
    }

    assert_redirected_to recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)
    refute_equal "should-not-change", parent_recording.reload.current_publishable&.slug
  end

  test "schedule page stays a full page when screens stay on pages" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    RecordingStudioPublishable.configuration.screens_in_modal = false

    get schedule_path_for(parent_recording)

    assert_response :success
    assert_includes response.body, "Pick when this goes live."
    refute_includes response.body, "publishable-schedule-screen"
    refute_includes response.body, "data-fp-screen"
  ensure
    RecordingStudioPublishable.configuration.screens_in_modal = true
  end

  test "a modal frame returns that screen and hides the page nav" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")
    screens = {
      "schedule" => ["Schedule", "Pick when this goes live."],
      "search" => ["SEO", "How this shows up in search."],
      "social" => ["Social", "How this looks when someone shares it."]
    }

    screens.each do |screen, (title, subtitle)|
      modal_id = screen_modal_id(parent_recording, screen)
      get send("#{screen}_path_for", parent_recording), headers: { "Turbo-Frame" => "#{modal_id}-screen" }

      assert_response :success
      frame = Nokogiri::HTML(response.body).at_css("turbo-frame##{modal_id}-screen")
      assert frame, screen
      assert_equal title, frame.at_css("[data-fp-screen]")["data-title"]
      refute_includes frame.text, subtitle
    end

    schedule_id = screen_modal_id(parent_recording, "schedule")
    get schedule_path_for(parent_recording), headers: { "Turbo-Frame" => "#{schedule_id}-screen" }
    assert_includes response.body, "data-controller=\"publishable-schedule\""
    assert_includes response.body, "Never"

    list_schedule_id = screen_modal_id(parent_recording, "schedule", renderer: "list")
    get schedule_path_for(parent_recording), headers: { "Turbo-Frame" => "#{list_schedule_id}-screen" }
    assert_response :success
    list_frame = Nokogiri::HTML(response.body).at_css("turbo-frame##{list_schedule_id}-screen")
    assert list_frame
    assert_equal "Schedule", list_frame.at_css("[data-fp-screen]")["data-title"]
  end

  test "a view-only frame request is forbidden and hides the draft" do
    parent_recording = unpublished_article(title: "Quiet draft")
    viewer = person_with_role(parent_recording, email: "publishables-modal-viewer@example.com", role: :view)
    modal_id = screen_modal_id(parent_recording, "schedule")
    sign_in viewer

    get schedule_path_for(parent_recording)
    assert_response :forbidden

    get schedule_path_for(parent_recording), headers: { "Turbo-Frame" => "#{modal_id}-screen" }

    assert_response :forbidden
    refute_includes response.body, "Quiet draft"
    refute_includes response.body, "publishable[publish_at]"
    refute_includes response.body, "publishable[slug]"
    assert_nil parent_recording.reload.publishable_child_recording
  end

  test "a modal schedule save closes the modal and matches a page save" do
    page_parent = build_publishable_parent(title: "Page schedule")
    modal_parent = build_publishable_parent(title: "Modal schedule")
    publish_at = 2.days.from_now.utc.strftime("%Y-%m-%dT%H:%M")
    attributes = { publish_at: publish_at, time_zone: "UTC" }

    patch recording_studio_publishable.publishable_path(recording_id: page_parent.id), params: {
      section: "schedule",
      publishable: attributes
    }
    page_publishable = page_parent.reload.current_publishable

    modal_id = screen_modal_id(modal_parent, "schedule")
    patch recording_studio_publishable.publishable_path(recording_id: modal_parent.id),
          params: { section: "schedule", publishable: attributes },
          headers: { "Turbo-Frame" => "#{modal_id}-screen" }

    assert_response :success
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_includes response.body, %(action="flat_pack_modal_close")
    assert_includes response.body, %(target="#{modal_id}")
    assert_includes response.body, "Saved."
    refute_includes response.body, "Published."
    refute_includes response.body, "publishable-after-publish"
    refute_includes response.body, "/live/"
    state_target = RecordingStudioPublishable::QuickActions::Presenter.targets_selector(modal_parent, :state)
    menu_target = RecordingStudioPublishable::QuickActions::Presenter.targets_selector(modal_parent, :menu_items)
    assert_includes response.body, %(targets="#{state_target}")
    assert_includes response.body, %(targets="#{menu_target}")

    modal_publishable = modal_parent.reload.current_publishable
    assert_equal page_publishable.status, modal_publishable.status
    assert_equal page_publishable.time_zone, modal_publishable.time_zone
    assert_in_delta page_publishable.publish_at.to_f, modal_publishable.publish_at.to_f, 1
    assert modal_publishable.scheduled_for_future?
  end

  test "a modal save with an invalid time returns the screen" do
    parent_recording = build_publishable_parent(title: "Broken schedule")
    modal_id = screen_modal_id(parent_recording, "schedule")

    patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id),
          params: { section: "schedule", publishable: { publish_at: "nope", time_zone: "UTC" } },
          headers: { "Turbo-Frame" => "#{modal_id}-screen" }

    assert_response :unprocessable_entity
    document = Nokogiri::HTML(response.body)
    frame = document.at_css("turbo-frame##{modal_id}-screen")
    assert frame
    assert_includes frame.text, "Publish at is invalid"
    frame.remove
    refute_includes document.text, "Publish at is invalid"
    refute_includes response.body, "fp-toast-region"
    assert_nil parent_recording.reload.current_publishable&.publish_at
  end

  test "a forged modal frame does not change a page save when modals are off" do
    parent_recording = build_publishable_parent(title: "Still a page")
    RecordingStudioPublishable.configuration.screens_in_modal = false
    modal_id = screen_modal_id(parent_recording, "schedule")

    publish_at = 2.days.from_now.utc.strftime("%Y-%m-%dT%H:%M")
    patch recording_studio_publishable.publishable_path(recording_id: parent_recording.id),
          params: { section: "schedule", publishable: { publish_at: publish_at, time_zone: "UTC" } },
          headers: { "Turbo-Frame" => "#{modal_id}-screen" }

    assert_redirected_to schedule_path_for(parent_recording)
  ensure
    RecordingStudioPublishable.configuration.screens_in_modal = true
  end

  test "schedule page redirects to the hub when scheduling is off" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    RecordingStudioPublishable.configuration.stub :schedule_enabled_for, false do
      get recording_studio_publishable.schedule_recording_publishable_path(recording_id: parent_recording.id)

      assert_redirected_to edit_path_for(parent_recording)
    end
  end

  test "hub omits schedule when scheduling is off" do
    parent_recording = build_publishable_parent(title: "Spring Release Notes")

    RecordingStudioPublishable.configuration.stub :schedule_enabled_for, false do
      get recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)

      assert_response :success
      refute_includes response.body, schedule_path_for(parent_recording)
      assert_includes response.body, search_path_for(parent_recording)
      assert_includes response.body, social_path_for(parent_recording)
    end
  end

  private

  def screen_modal_id(parent_recording, screen, renderer: "dropdown")
    wrapper = RecordingStudioPublishable::QuickActions::Presenter.wrapper_id(parent_recording)
    "#{wrapper}-#{renderer}-#{screen}"
  end

  def edit_path_for(parent_recording)
    recording_studio_publishable.edit_recording_publishable_path(recording_id: parent_recording.id)
  end

  def schedule_path_for(parent_recording)
    recording_studio_publishable.schedule_recording_publishable_path(recording_id: parent_recording.id)
  end

  def search_path_for(parent_recording)
    recording_studio_publishable.search_recording_publishable_path(recording_id: parent_recording.id)
  end

  def social_path_for(parent_recording)
    recording_studio_publishable.social_recording_publishable_path(recording_id: parent_recording.id)
  end

  def preview_path_for(parent_recording)
    recording_studio_publishable.preview_recording_publishable_path(recording_id: parent_recording.id)
  end

  def hub_list_titles
    Nokogiri::HTML(response.body).css("[role=listitem] p.font-medium").map { |node| node.text.strip }
  end

  def create_social_image_attachment!(publishable_recording)
    blob = ActiveStorage::Blob.create_and_upload!(
      io: StringIO.new("image-bytes"),
      filename: "hero.png",
      content_type: "image/png"
    )
    attachment = RecordingStudioAttachable::Attachment.build_from_blob(blob: blob, name: "Hero image")
    attachment.save!

    RecordingStudio::Recording.create!(recordable: attachment, parent_recording: publishable_recording)
  end

  def build_page_parent(title:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Publishable workspace"))
    page = Page.create!(title: title)
    parent_recording = RecordingStudio::Recording.create!(recordable: page, parent_recording: root)
    grant_edit_access!(root)
    parent_recording
  end

  def schedule_parent_recording!(parent_recording)
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "later", status: "published", publish_at: 2.days.from_now, time_zone: "UTC" }
    ).value!
  end

  def turbo_publish_path(parent_recording, transition: "publish")
    recording_studio_publishable.transition_recording_publishable_path(
      recording_id: parent_recording.id,
      transition: transition,
      inline: 1
    )
  end

  def turbo_headers
    { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def public_url_for(parent_recording)
    RecordingStudioPublishable::ShareButtonUrl.absolute(parent_recording.reload, base_url: "http://www.example.com")
  end

  def live_celebration_path(parent_recording)
    "/live/#{parent_recording.id}"
  end

  def with_reload(recordable_class, value)
    previous = RecordingStudio.capability_options(:publishable, for: recordable_class).to_h.symbolize_keys
    RecordingStudio.set_capability_options(:publishable, on: recordable_class, **previous.merge(reload: value))
    yield
  ensure
    RecordingStudio.set_capability_options(:publishable, on: recordable_class, **previous) if previous
  end

  def follow_reload_of_home!
    get "/"
  end

  def with_after_publish(recordable_class, **overrides)
    previous = RecordingStudio.capability_options(:publishable, for: recordable_class).to_h.symbolize_keys
    RecordingStudio.set_capability_options(:publishable, on: recordable_class, **previous.merge(overrides))
    yield
  ensure
    RecordingStudio.set_capability_options(:publishable, on: recordable_class, **previous) if previous
  end

  def without_after_publish(recordable_class)
    previous = RecordingStudio.capability_options(:publishable, for: recordable_class).to_h.symbolize_keys
    RecordingStudio.set_capability_options(:publishable, on: recordable_class, **previous.except(:toast, :modal))
    yield
  ensure
    RecordingStudio.set_capability_options(:publishable, on: recordable_class, **previous) if previous
  end

  def with_modal_counter(recordable_class, calls, &)
    modal = lambda { |recording|
      calls << recording
      "/live/#{recording.id}"
    }
    with_after_publish(recordable_class, modal: modal, &)
  end

  def build_publishable_parent(title:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Publishable workspace"))
    parent_recording = RecordingStudio::Recording.create!(recordable: Article.create!(title: title),
                                                          parent_recording: root)
    grant_edit_access!(root)
    parent_recording
  end

  def publish_parent_recording!(parent_recording)
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      actor: @user,
      attributes: { slug: "spring-release-notes", status: "published" }
    ).value!
  end

  def with_revise_raising(error)
    RecordingStudio::Recording.class_eval do
      alias_method :revise_before_failure_test, :revise
      define_method(:revise) { |*_args, **_kwargs, &_block| raise error }
    end
    yield
  ensure
    RecordingStudio::Recording.class_eval do
      alias_method :revise, :revise_before_failure_test
      remove_method :revise_before_failure_test
    end
  end

  def assert_publish_line_waits_for_the_modal(body, line)
    document = Nokogiri::HTML.fragment(body)
    held = document.css("template[data-publishable-after-publish-toast]")
    assert_equal 1, held.size
    assert_includes held.first.inner_html, "fp-toast-region"
    assert_includes CGI.unescapeHTML(held.first.inner_html), line

    held.remove
    visible = CGI.unescapeHTML(document.to_html)
    refute_includes visible, "fp-toast-region"
    refute_includes visible, line
  end

  def assert_publish_line_is_live(body, line)
    document = Nokogiri::HTML.fragment(body)
    assert_empty document.css("template[data-publishable-after-publish-toast]")
    assert_includes body, "fp-toast-region"
    assert_includes CGI.unescapeHTML(body), line
  end

  def assert_only_after_publish_uses_a_single_target
    targets = response.body.scan(/<turbo-stream[^>]*\starget="([^"]+)"/).flatten
    assert_equal ["publishable-after-publish-root"], targets
  end

  def assert_targets(recording, *parts)
    presenter = RecordingStudioPublishable::QuickActions::Presenter
    parts.each do |part|
      assert_includes response.body, %(targets="#{presenter.targets_selector(recording, part)}")
    end
  end

  def with_warnings_for(callback)
    previous = RecordingStudioPublishable.configuration.warnings_for
    RecordingStudioPublishable.configuration.warnings_for = callback
    yield
  ensure
    RecordingStudioPublishable.configuration.warnings_for = previous
  end

  def grant_edit_access!(root_recording)
    result = RecordingStudioAccessible.bootstrap_owner_access!(
      recording: root_recording,
      actor: @user
    )
    result.respond_to?(:value!) ? result.value! : result
  end

  def unpublished_article(title:)
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "#{title} workspace"))
    parent_recording = RecordingStudio::Recording.create!(
      recordable: Article.create!(title: title),
      parent_recording: root
    )
    grant_edit_access!(root)
    assert_nil parent_recording.publishable_child_recording
    parent_recording
  end

  def person_with_role(parent_recording, email:, role:)
    person = User.find_or_create_by!(email: email) do |user|
      user.password = TEST_PASSWORD
      user.password_confirmation = TEST_PASSWORD
    end
    result = RecordingStudioAccessible.grant_access(
      recording: parent_recording.root_recording,
      actor: person,
      role: role,
      manager_actor: @user
    )
    result.respond_to?(:value!) ? result.value! : result
    person
  end

  def assert_preview_creates_no_records(parent_recording)
    before = database_row_counts

    get preview_path_for(parent_recording)

    yield
    assert_nil parent_recording.reload.publishable_child_recording
    assert_equal before, database_row_counts
  end

  def assert_draft_preview(parent_recording)
    assert_includes response.body, parent_recording.recordable.title
    assert_includes response.body, "Rendered through:"
    assert_includes response.body, '<meta name="robots" content="noindex,nofollow">'
    assert_includes response.body, "Preview"
    refute_includes response.body, '<link rel="canonical"'
  end

  def database_row_counts
    connection = ActiveRecord::Base.connection
    skipped = %w[schema_migrations ar_internal_metadata]
    connection.tables.sort.each_with_object({}) do |table, counts|
      next if skipped.include?(table)

      quoted = connection.quote_table_name(table)
      counts[table] = connection.select_value("SELECT COUNT(*) FROM #{quoted}").to_i
    end
  end
end
