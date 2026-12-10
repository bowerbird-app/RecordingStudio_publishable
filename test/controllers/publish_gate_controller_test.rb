# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../test_helper"
require_relative "../dummy/config/environment"
require "devise/test/integration_helpers"
require "rails/test_help"

class PublishGateControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  GATE = RecordingStudioPublishable::PublishGate::NAME
  CHECK = "publish_gate_controller.paid_plan"
  REASON = "Publishing is part of the paid plan."
  PASSWORD = "PublishGatePassword!2026"

  setup do
    @user = User.create!(
      email: "publish-gate-controller-#{SecureRandom.hex(4)}@example.com",
      password: PASSWORD,
      password_confirmation: PASSWORD
    )
    sign_in @user
    @parent = build_parent
  end

  teardown do
    RecordingStudio::Gates.unregister(GATE, CHECK)
  end

  test "a denied publish redirects when the check sets redirect_to and the page stays private" do
    draft_slug!
    register_denial(redirect_to: "/plans")

    patch transition_path("publish")

    assert_redirected_to "/plans"
    assert_private_draft
    assert_public_missing
  end

  test "a denied publish re-renders with the default message when the check gives no reason" do
    register_check { false }

    patch transition_path("publish")

    assert_response :unprocessable_entity
    assert_includes Nokogiri::HTML(response.body).text, "This can't go live yet."
    assert_nil @parent.reload.publishable_child_recording
    refute @parent.currently_published?
  end

  test "an inline publish denial shows the reason and does not make the page public" do
    draft_slug!
    register_denial

    patch transition_path("publish"),
          params: { inline: 1 },
          headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :unprocessable_entity
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_includes response.body, REASON
    assert_includes response.body, "fp-toast-region"
    assert_includes response.body, "flat-pack--toast"
    assert_private_draft
    assert_public_missing
  end

  test "a modal schedule denial returns 422 inside the modal even when redirect_to is set" do
    register_denial(redirect_to: "/plans")
    modal_id = screen_modal_id(@parent, "schedule")

    patch recording_studio_publishable.publishable_path(recording_id: @parent.id),
          params: {
            section: "schedule",
            publishable: { publish_at: "2099-06-01T09:00", time_zone: "UTC" }
          },
          headers: { "Turbo-Frame" => "#{modal_id}-screen" }

    assert_response :unprocessable_entity
    document = Nokogiri::HTML(response.body)
    frame = document.at_css("turbo-frame##{modal_id}-screen")
    assert frame
    assert_includes frame.text, REASON
    frame.remove
    refute_includes document.text, REASON
    refute_includes response.body, "fp-toast-region"
    refute_includes response.body, "flat-pack--toast"
    assert_nil @parent.reload.current_publishable&.publish_at
    refute @parent.currently_published?
  end

  test "json publish denial returns the code and the reason" do
    register_denial

    patch transition_path("publish"), as: :json

    assert_response :forbidden
    body = JSON.parse(response.body)
    assert_equal "paid_plan", body.dig("error", "code")
    assert_equal REASON, body.dig("error", "reason")
    assert_equal false, body.fetch("just_published")
    refute_includes response.body, "/blogs/"
    refute_includes response.body, "/live/"
    assert_nil @parent.reload.publishable_child_recording
  end

  test "json schedule denial returns the code and the reason" do
    register_denial

    patch recording_studio_publishable.publishable_path(recording_id: @parent.id),
          params: {
            section: "schedule",
            publishable: { publish_at: "2099-06-01T09:00", time_zone: "UTC" }
          },
          as: :json

    assert_response :forbidden
    body = JSON.parse(response.body)
    assert_equal "paid_plan", body.dig("error", "code")
    assert_equal REASON, body.dig("error", "reason")
    assert_equal false, body.fetch("just_published")
    refute_includes response.body, "/blogs/"
    refute_includes response.body, "/live/"
    refute @parent.reload.currently_published?
  end

  test "unpublish still works while a deny check is registered" do
    publish_live!
    register_denial

    patch transition_path("unpublish")

    assert_response :redirect
    assert @parent.reload.current_publishable.draft_state?
    refute @parent.currently_published?
    assert_public_missing
  end

  test "a denied turbo publish does not toast, open a modal, or ask the host for a path" do
    draft_slug!
    calls = []
    previous = RecordingStudio.capability_options(:publishable, for: Article).to_h.symbolize_keys
    modal = lambda { |recording|
      calls << recording
      "/live/#{recording.id}"
    }
    RecordingStudio.set_capability_options(:publishable, on: Article, **previous.merge(toast: true, modal: modal))
    register_denial

    patch transition_path("publish"), headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :unprocessable_entity
    assert_empty calls
    refute_includes response.body, "Published."
    refute_includes response.body, "publishable-after-publish"
    refute_includes response.body, "/live/"
    refute_includes response.body, "/blogs/"
    refute @parent.reload.currently_published?
  ensure
    RecordingStudio.set_capability_options(:publishable, on: Article, **previous) if previous
  end

  test "an already live page stays on the public route when publish is denied" do
    child = publish_live!
    register_denial

    patch transition_path("publish")

    assert_response :redirect
    assert @parent.reload.currently_published?
    get "/blogs/#{child.id}/launch-notes"
    assert_response :success
    assert_includes response.body, "Launch notes"
  end

  private

  def build_parent
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Gate pages"))
    parent = RecordingStudio::Recording.create!(
      recordable: Article.create!(title: "Launch notes"),
      parent_recording: root
    )
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: @user)
    result.respond_to?(:value!) ? result.value! : result
    parent
  end

  def draft_slug!
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: @parent,
      actor: @user,
      attributes: { slug: "launch-notes", status: "draft" }
    ).value!
  end

  def publish_live!
    RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: @parent,
      actor: @user,
      attributes: { slug: "launch-notes", status: "published" }
    ).value!
  end

  def transition_path(transition)
    recording_studio_publishable.transition_recording_publishable_path(
      recording_id: @parent.id,
      transition: transition
    )
  end

  def screen_modal_id(parent, screen)
    wrapper = RecordingStudioPublishable::QuickActions::Presenter.wrapper_id(parent)
    "#{wrapper}-dropdown-#{screen}"
  end

  def register_denial(redirect_to: nil)
    register_check do
      RecordingStudio::GateDecision.deny(reason: REASON, code: :paid_plan, redirect_to: redirect_to)
    end
  end

  def register_check(&)
    RecordingStudio.register_gate(GATE, CHECK, &)
  end

  def assert_private_draft
    publishable = @parent.reload.current_publishable
    assert publishable.draft_state? if publishable
    assert_nil publishable&.publish_at
    refute @parent.currently_published?
  end

  def assert_public_missing
    child = @parent.reload.publishable_child_recording
    return if child.nil?

    get "/blogs/#{child.id}/launch-notes"
    assert_response :not_found
  end
end
