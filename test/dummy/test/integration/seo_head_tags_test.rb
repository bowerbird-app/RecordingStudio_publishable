# frozen_string_literal: true

require "test_helper"

class SeoHeadTagsDummyTest < ActionDispatch::IntegrationTest
  test "action view loads seo_head_tags without including application helper" do
    assert_includes ActionView::Base.ancestors, RecordingStudioPublishable::SeoHelper
    refute_includes RecordingStudioPublishable::SeoHelper.instance_methods, :publishable_head_tags
  end

  test "seo_head_tags is available on host helpers and fills standalone tags" do
    html = ApplicationController.helpers.seo_head_tags(
      title: "Help",
      description: "Find an answer.",
      canonical_url: "https://example.test/help",
      layout_slots: false
    )

    assert_includes html, '<meta property="og:type" content="website">'
    assert_includes html, '<link rel="canonical" href="https://example.test/help">'
    assert_equal "Studio", html[/property="og:site_name" content="([^"]*)"/, 1]
    assert_equal RecordingStudioPublishable::Publishable::DEFAULT_ROBOTS,
                 RecordingStudioPublishable::HeadTags::DEFAULT_ROBOTS
  end

  test "action view includes publishable head helpers" do
    assert_includes ActionView::Base.ancestors, RecordingStudioPublishable::HeadTagsHelper
    assert_includes ActionView::Base.instance_methods, :publishable_head_tags
    assert_includes ActionView::Base.instance_methods, :publishable_document_title
    assert_equal "", ApplicationController.helpers.publishable_head_tags.to_s
    assert_nil ApplicationController.helpers.publishable_document_title
    refute_includes RecordingStudioPublishable::SeoHelper.instance_methods, :publishable_head_tags
    refute_includes RecordingStudioPublishable::SeoHelper.instance_methods, :publishable_document_title
  end
end
