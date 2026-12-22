# frozen_string_literal: true

require "test_helper"
require "securerandom"

class PublicNotFoundDummyTest < ActionDispatch::IntegrationTest
  test "missing public html page renders the flatpack 404 in the default layout" do
    get "/published/#{SecureRandom.uuid}/missing-dummy-page"

    assert_response :not_found
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_select "html[data-theme=rounded]"
    assert_select "body[data-recording-studio-default-layout='true']"
    assert_select ".fp-empty-state"
    assert_select "h3", text: "This page isn't here"
    assert_select "link[href*='flat_pack/application']"
  end

  test "unpublished public html page hides the draft title" do
    root = RecordingStudio::Recording.create!(recordable: Workspace.create!(name: "Dummy 404 workspace"))
    parent_recording = RecordingStudio::Recording.create!(
      recordable: Page.create!(title: "Secret dummy draft"),
      parent_recording: root
    )
    publishable_recording = RecordingStudioPublishable::Services::Publishables::Update.call(
      parent_recording: parent_recording,
      attributes: { slug: "secret-dummy-draft", status: "draft" }
    ).value

    get "/published/#{publishable_recording.id}/other-dummy-slug"

    assert_response :not_found
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_select ".fp-empty-state"
    refute_includes response.body, "Secret dummy draft"
    refute_includes response.body, "secret-dummy-draft"
  end

  test "missing public json page stays a bare not found" do
    get "/published/#{SecureRandom.uuid}/missing-dummy-page.json"

    assert_response :not_found
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_empty response.body
  end
end
