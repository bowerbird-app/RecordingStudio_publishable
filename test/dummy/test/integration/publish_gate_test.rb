# frozen_string_literal: true

require "test_helper"

class PublishGateTest < ActionDispatch::IntegrationTest
  GATE = RecordingStudioPublishable::PublishGate::NAME
  CHECK = "publish_gate_api.paid_plan"
  REASON = "Publishing is part of the paid plan."

  setup do
    @user = User.create!(
      email: "publish-gate-api-#{SecureRandom.hex(4)}@example.com",
      password: "PublishGateApiPassword!2026",
      password_confirmation: "PublishGateApiPassword!2026"
    )
    Current.actor = @user
    @root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Gate API"))
    @access = owner_access(@root)
    @article = RecordingStudio::Recording.create!(
      recordable: Article.create!(title: "Launch"),
      parent_recording: @root
    )
    RecordingStudio.enable_capability(:api_access_point, on: "Workspace")
    RecordingStudioApi.register_recordable_type_api(
      "Article",
      capability_actions: %i[publish unpublish update_publishable]
    )
    @token = bearer_token(@access)
  end

  teardown do
    Current.actor = nil
    RecordingStudio::Gates.unregister(GATE, CHECK)
  end

  test "api publish works when no checks are registered" do
    refute RecordingStudio::Gates.registered?(GATE)

    post action_path("publish"), headers: bearer_headers, as: :json

    assert_response :success
    assert_equal "published", JSON.parse(response.body).fetch("status")
    assert @article.reload.currently_published?
  end

  test "api publish denial returns forbidden with the reason and writes nothing" do
    seen = {}
    register_check do |actor:, recording:, **|
      seen[:actor] = actor
      seen[:recording] = recording
      RecordingStudio::GateDecision.deny(reason: REASON, code: :paid_plan)
    end

    assert_no_difference -> { RecordingStudio::Event.count } do
      post action_path("publish"), headers: bearer_headers, as: :json
    end

    assert_response :forbidden
    body = JSON.parse(response.body)
    assert_equal "forbidden", body.dig("error", "code")
    assert_equal REASON, body.dig("error", "message")
    assert_equal @article, seen[:recording]
    assert_equal "User", seen[:actor].owner_type
    assert_equal @user, seen[:actor].owner
    assert_nil @article.reload.publishable_child_recording
    refute @article.currently_published?
    refute_includes response.body, "just_published"
    refute_includes response.body, "public_url"
    refute_includes response.body, "/blogs/"
    refute_includes response.body, "/live/"
  end

  test "api schedule denial returns forbidden and leaves the page private" do
    register_check { RecordingStudio::GateDecision.deny(reason: REASON, code: :paid_plan) }

    patch action_path("update_publishable"),
          params: { status: "published", publish_at: "2099-06-01T09:00", time_zone: "UTC", slug: "later" },
          headers: bearer_headers,
          as: :json

    assert_response :forbidden
    body = JSON.parse(response.body)
    assert_equal "forbidden", body.dig("error", "code")
    assert_equal REASON, body.dig("error", "message")
    assert_nil @article.reload.current_publishable
    refute @article.currently_published?
    refute_includes response.body, "just_published"
    refute_includes response.body, "public_url"
    refute_includes response.body, "/live/"
  end

  test "api unpublish still works while a deny check is registered" do
    post action_path("publish"), headers: bearer_headers, as: :json
    assert_response :success
    register_check { RecordingStudio::GateDecision.deny(reason: REASON, code: :paid_plan) }

    post action_path("unpublish"), headers: bearer_headers, as: :json

    assert_response :success
    assert_equal "draft", JSON.parse(response.body).fetch("status")
    assert @article.reload.current_publishable.draft_state?
    refute @article.currently_published?
  end

  test "api search and social edits still save while a deny check is registered" do
    post action_path("publish"), headers: bearer_headers, as: :json
    assert_response :success
    register_check { RecordingStudio::GateDecision.deny(reason: REASON, code: :paid_plan) }

    patch action_path("update_publishable"),
          params: { seo_title: "Launch day", social_title: "Share it" },
          headers: bearer_headers,
          as: :json

    assert_response :success
    publishable = @article.reload.current_publishable
    assert_equal "Launch day", publishable.seo_title
    assert_equal "Share it", publishable.social_title
    assert @article.currently_published?
  end

  private

  def action_path(action_name)
    recording_studio_api.api_v1_resource_action_path("articles", @article.id, action_name)
  end

  def bearer_headers
    { "Authorization" => "Bearer #{@token}" }
  end

  def owner_access(recording)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: recording, actor: @user)
    result.respond_to?(:value!) ? result.value! : result
  end

  def bearer_token(access_recording)
    payload = RecordingStudioApi::Services::ProvisionApiClient.call(
      access_point_recording: access_recording.parent_recording || access_recording.root_recording,
      manager_actor: access_recording.recordable.actor,
      role: access_recording.recordable.role,
      name: "Publish gate"
    )
    raise payload.error unless payload.success?

    token_result = RecordingStudioApi::Services::IssueOauthAccessToken.call(
      grant_type: "client_credentials",
      client_id: payload.value.fetch(:credential).oauth_client_id,
      client_secret: payload.value.fetch(:token)
    )
    raise token_result.error unless token_result.success?

    token_result.value.fetch(:access_token)
  end

  def register_check(&block)
    RecordingStudio.register_gate(GATE, CHECK, &block)
  end
end
